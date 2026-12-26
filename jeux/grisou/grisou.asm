; GARE AU GRISOU - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Un mineur descend dans des puits eboules et en remonte les lampes. Les
; rochers tombent et roulent. Le grisou monte, glisse sous les plafonds et
; saute a la premiere flamme. L'eau envahit les galeries. Des etais retiennent
; ce qui menace. Assez de lampes, et la cage s'ouvre.
; Fleches : avancer. Espace et fleche : creuser, prendre, poser ou reprendre un
; etai sans avancer. P : pause. R : recommencer. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/grisou/grisou.asm GRISOU
;
; PRINCIPES
; - Le puits fait 32 cases sur 20, bord compris. Une case vaut 8 points sur 6,
;   soit 4 caracteres sur 2 : tout glisse d'un caractere a la fois.
; - Un temps du jeu dure quatre images. Chaque image traite un quart du puits,
;   de haut en bas : l'ordre est le meme que si tout etait fait d'un coup.
; - Octet d'une case : au repos, numero du dessin x 4. En mouvement, bit 7,
;   nature (bits 6 a 4), direction (3 et 2), sens du grisou (1), parite du
;   temps ou elle a bouge (0). Une case en mouvement est vide dans RENDER, puis
;   OVERLAY y dessine l'objet, a mi-chemin.
; - Rien n'est tire au sort pendant le jeu : les memes touches donnent la meme
;   partie. La demonstration n'est donc qu'une suite de touches.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.
; - Directions : 0 haut, 1 gauche, 2 bas, 3 droite.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; rangee des fleches et de la barre d'espace
KEYP    EQU 3804H           ; rangee des touches P et R
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
BUF     EQU 4800H           ; image en preparation : 18 rangees de 128. Cette memoire
                            ; est celle du BASIC, libre une fois le jeu lance
VIEW    EQU BUF+128+4       ; la premiere case visible ; une marge autour
MAP     EQU 7900H           ; le puits, 32 cases par rangee
VARS    EQU 7B80H
TOP     EQU 7C00H           ; dessins, moitie haute ; la basse suit
STACK   EQU 7FF0H

TICKS   EQU 178             ; passages par image
FS      EQU 4960            ; passages par seconde, mesure
ROWS    EQU 14              ; rangees de l'ecran prises par le puits
SECOND  EQU 7               ; temps du jeu par unite d'air
PUSHES  EQU 3               ; temps pour ebranler un rocher
LEVELS  EQU 16
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Une case au repos.
EARTH   EQU 4
WALL    EQU 8
STEEL   EQU 12
PROP    EQU 16
CAGE    EQU 20
CAGEO   EQU 24
HELMET  EQU 28
ACTIVE  EQU 32              ; a partir d'ici, la case vit
ROCK    EQU 32
LAMP    EQU 36
WATER   EQU 40
WATERN  EQU 44              ; eau toute fraiche : ne coule pas encore
GASL    EQU 48
GASR    EQU 52
GASX    EQU 56              ; va sauter
FIRE1   EQU 60
FIRE2   EQU 64
FIRE3   EQU 68
RAT     EQU 80              ; quatre directions
MINER   EQU 96
WALKR   EQU 100             ; deux dessins vers la droite, deux vers la gauche
; En mouvement : ROCK et LAMP x 4, puis les autres.
MROCK   EQU 80H
MLAMP   EQU 90H
MGAS    EQU 0A0H
MRAT    EQU 0B0H
MMINER  EQU 0C0H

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
        ld hl,MAP               ; la memoire de travail a zero
        ld de,MAP+1
        ld bc,STACK-MAP-1
        ld (hl),0
        ldir
        ld hl,1887
        ld (SEED),hl
        ld a,1
        ld (FIRST),a
        ld hl,DEMO1
        ld (WAITING),hl
        call TILEPAGES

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
        call SPARKLE
        pop bc
        call WAITED
        jr .note
.wait:  ld b,40                 ; l'air est fini : un silence
.beat:  push bc
        call SPARKLE
        ld b,13
.idle:  push bc
        ld a,60
        call PAUSEB
        pop bc
        ld c,0
        call WAITED
        djnz .idle
        ld c,3
        call WAITED
        pop bc
        djnz .beat
        jr .again

; Une touche ? Espace commence, les fleches changent de puits, une autre remet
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
        bit 6,a
        ld a,(FIRST)
        ld b,4
        jr nz,.more
        ld b,-4
.more:  add a,b
        and 15                  ; 1, 5, 9 ou 13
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
        ld (LEVEL),a
        ld a,3
        ld (LIVES),a
        ld hl,0
        ld (SCORE),hl
        ld (SCORE+1),hl

NEWSHAFT: ld sp,STACK
        call QUIET
        ld hl,LEVEL
        inc (hl)
        ld a,(hl)
        cp LEVELS+1
        jr c,.ok
        ld (hl),1
        call FINALE
        ld hl,ROUND
        inc (hl)
.ok:    call BUILD
        call CARD
        jr ENTER

NEWLIFE: ld sp,STACK
        call QUIET
        call BUILD
ENTER:  call SNAP
        call SCREEN
        call HUD
        call RENDER
        call OVERLAY
        ld b,1                  ; le puits se decouvre de haut en bas
.show:  ld a,b
        ld (SHOWN),a
        push bc
        call BLIT
        ld a,60
        call PAUSEB
        pop bc
        inc b
        ld a,b
        cp ROWS+1
        jr nz,.show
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
        call READKEYS
        call LOGIC
        TICK
        call CAMERA
        call RENDER
        call OVERLAY
        call BLIT
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        ld hl,PHASE
        ld a,(hl)
        inc a
        and 3
        ld (hl),a
        call IDLE

        call DEMOKEY
        ld a,(DIED)
        or a
        jr z,.alive
        dec a
        ld (DIED),a
        cp 1
        jp z,DEATH
        jr .keys
.alive: ld a,(DONE)
        or a
        jr z,.keys
        dec a
        ld (DONE),a
        cp 1
        jp z,CLEARED
.keys:  ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)
        rra
        push af
        call c,PAUSE
        pop af
        and 2
        jp z,MAIN
        ld a,(DIED)             ; R : cet essai est perdu
        ld hl,DONE
        or (hl)
        jp nz,MAIN
        jp DEATH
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

DEATH:  ld hl,LIVES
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

; Remonte : l'air qui reste vaut des points.
CLEARED: ld hl,JCLEAR
        call PLAYALL
.air:   ld a,(AIR)
        or a
        jr z,.end
        call BREATHE
        ld bc,10H
        call SCOREUP
        exx
        ld de,1500*1024/FS
        ld c,3
        exx
        ld a,TICKS/2
        call PAUSEB
        call DEMOKEY
        jr .air
.end:   ld a,12
        call FREEZE
        ld a,(DEMO)
        or a
        jp nz,NEWGAME           ; la demonstration passe a un autre puits
        jp NEWSHAFT

; Une unite d'air de moins : la jauge perd un point.
BREATHE: ld hl,AIR
        dec (hl)
        ld a,(hl)
        ld e,a
        srl e
        ld d,0
        ld hl,VIDEO+15*64+4
        add hl,de
        rra
        ld (hl),95H
        ret c
        ld (hl),80H
        ret

; ======================================================================
; TOUCHES
; ======================================================================
; A chaque image : EDGE garde ce qui vient d'etre enfonce, meme si le temps du
; mineur n'est pas encore venu.
READKEYS: ld a,(KEYS)
        ld b,a
        ld hl,OLDK
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        ld hl,EDGE
        ld c,a
        or (hl)
        ld (hl),a
        ld a,c
        and 78H
        ret z
        ld (LASTB),a
        ret

; -> A direction ou 255, C : 80H avec Espace.
INPUT:  ld a,(DEMO)
        or a
        jr nz,TAPED
        ld hl,EDGE
        ld a,(OLDK)
        or (hl)
        ld (hl),0
        ld b,a
        and 80H
        ld c,a
        ld a,(LASTB)            ; la derniere fleche enfoncee l'emporte
        and b
        jr nz,.dir
        ld a,b
        and 78H
        jr nz,.dir
        dec a
        ret
.dir:   ld b,0
        bit 3,a                 ; haut
        jr nz,.set
        inc b
        bit 5,a                 ; gauche
        jr nz,.set
        inc b
        bit 4,a                 ; bas
        jr nz,.set
        inc b
.set:   ld a,b
        ret

; La partie enregistree : bits 7 a 4 duree moins un, 3 espace, 2 a 0 direction
; plus un, 0 pour attendre.
TAPED:  ld hl,(TAPE)
        ld a,(TAPEN)
        or a
        jr nz,.same
        ld a,(hl)
        rrca
        rrca
        rrca
        rrca
        and 15
        inc a
.same:  dec a
        ld (TAPEN),a
        ld b,(hl)
        jr nz,.keep
        inc hl
        ld (TAPE),hl
.keep:  ld a,b
        and 8
        rlca
        rlca
        rlca
        rlca
        ld c,a
        ld a,b
        and 7
        dec a
        ret

; ======================================================================
; LA VIE DU PUITS
; ======================================================================
LOGIC:  ld a,(PHASE)
        or a
        call z,NEWTICK
        call ANIMATE
        ld a,(PHASE)
        add a,a
        ld e,a
        ld d,0
        ld hl,BANDS
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld b,20
.l:
        TICK
        REPT 8
        ld a,(hl)
        cp ACTIVE
        call nc,ACT
        inc hl
        ENDR
        djnz .l
        ret

; Un temps commence.
NEWTICK: ld hl,TICKN
        inc (hl)
        ld a,(hl)
        and 1
        ld (PAR),a
        ld hl,FLOWC             ; l'eau coule-t-elle ce temps-ci ?
        dec (hl)
        ld a,0
        jr nz,.dry
        ld a,(FLOWN)
        ld (hl),a
        ld a,1
.dry:   ld (FLOWF),a
        ld a,(DIED)
        ld hl,DONE
        or (hl)
        ret nz
        ld hl,AIRC
        dec (hl)
        ret nz
        ld (hl),SECOND
        call BREATHE
        ld a,(AIR)
        or a
        jr z,.out
        cp 11
        ret nc
        ld hl,XALARM
        ld a,7
        jp SAY
.out:   ld hl,(MPOS)            ; plus d'air
        ld (hl),HELMET

; Le mineur est perdu. L'appelant a rempli sa case.
KILL:   ld a,(DIED)
        or a
        ret nz
        ld a,60
        ld (DIED),a
        push hl
        ld hl,0
        ld (MPOS),hl
        ld hl,XDEATH
        ld a,9
        call SAY
        pop hl
        ret

; HL la case, A son octet. Rend HL et B.
ACT:    or a
        jp m,MOVED
        cp LAMP+1
        jr c,STILL
        cp MINER
        jp z,MINE
        cp RAT
        jp nc,RATS
        cp WATER
        jp z,FLOWS
        cp WATERN
        jr z,.calm
        cp GASX
        jp z,BOOM
        jp c,GAS
        cp FIRE3
        jr z,.out
        add a,4
        ld (hl),a
        ret
.out:   ld (hl),0
        ret
.calm:  ld (hl),WATER
        ret

; Rocher ou lampe, C son octet au repos. Tombe si la case du dessous est vide,
; coule dans l'eau, roule sur un rocher ou une lampe.
STILL:  ld c,a
FALLS:  ld de,32
        add hl,de
        ld a,(hl)
        or a
        jr z,.fall
        cp ROCK
        jr z,.round
        cp LAMP
        jr z,.round
        cp WATER
        jr z,.fall
        or a
        sbc hl,de
        ret
.fall:  ld d,a                  ; ce qui prend sa place : vide ou eau
        ld a,(PAR)
        add a,8                 ; vers le bas
        add a,c
        add a,c
        add a,c
        add a,c
        ld (hl),a
        ld a,d
        ld de,-32
        add hl,de
        ld (hl),a
        ret
.round: dec hl
        ld a,(hl)
        ld de,-32
        add hl,de               ; la case de gauche
        or (hl)
        jr z,.left
        ld de,34
        add hl,de               ; sous la case de droite
        ld a,(hl)
        ld de,-32
        add hl,de
        or (hl)
        jr z,.right
        dec hl
        ret
.left:  ld a,(PAR)
        add a,4
        add a,c
        add a,c
        add a,c
        add a,c
        ld (hl),a
        inc hl
        ld (hl),0
        ret
.right: ld a,(PAR)
        add a,12
        add a,c
        add a,c
        add a,c
        add a,c
        ld (hl),a
        dec hl
        ld (hl),0
        ret

; Ce qui bougeait au temps d'avant.
MOVED:  ld d,a
        ld a,(PAR)
        xor d
        rra
        ret nc                  ; a deja bouge pendant ce temps
        ld a,d
        and 70H
        ld c,ROCK
        jr z,.heavy
        ld c,LAMP
        cp 10H
        jr z,.heavy
        cp 30H
        ld a,d
        jp c,GAS
        jp z,RATS
        jp MINE
.heavy:
        TICK
        ld de,32
        add hl,de
        ld a,(hl)
        cp GASL                 ; en dessous, rien qui craigne un choc
        jr nc,.hit
        sbc hl,de
        inc hl                  ; la retenue de CP a ete otee en trop
.soft:  call FALLS
        ld a,(hl)
        or a
        ret p                   ; il est reparti
        ld (hl),c
        push hl
        ld hl,XTHUD
        ld a,c
        cp ROCK
        jr z,.thud
        ld hl,XCLINK
.thud:  ld a,3
        call SAY
        pop hl
        ret
.hit:   call KIND
        jr z,.other
        dec a
        jr z,.spark
        push af
        ld a,(PAR)              ; ecrase
        add a,8
        add a,c
        add a,c
        add a,c
        add a,c
        ld (hl),a
        ld de,-32
        add hl,de
        ld (hl),0
        pop af
        dec a
        jp nz,KILL
        push hl
        push bc
        ld bc,200H
        call SCOREUP
        ld hl,XSQUEAK
        ld a,6
        call SAY
        pop bc
        pop hl
        ret
.spark: push hl
        call BOOM
        pop hl
        ld de,-32
        add hl,de
        ret
.other: ld de,-32
        add hl,de
        jr .soft

; Octet A -> 1 grisou, 2 rat, 3 mineur, sinon 0 et Z.
KIND:   or a
        jp m,.moving
        cp GASX+1
        jr c,.gas
        cp RAT
        jr c,.none
        cp MINER
        jr c,.rat
.miner: ld a,3
        or a
        ret
.moving: and 70H
        cp 20H
        jr c,.none
        jr z,.gas
        cp 30H
        jr nz,.miner
.rat:   ld a,2
        or a
        ret
.gas:   ld a,1
        or a
        ret
.none:  xor a
        ret

; Le mineur est-il a cote de la case HL ? Z si oui.
BESIDE: ld de,(MPOS)
        or a
        sbc hl,de
        ld a,h
        or a
        ld a,l                  ; HL est rendu par l'appelant
        jr z,.after
        inc h
        ret nz
        cp 0FFH
        ret z
        cp 0E0H
        ret
.after: cp 1
        ret z
        cp 32
        ret

; Le grisou : un temps sur deux. Monte, sinon glisse, sinon fait demi-tour.
GAS:    ld c,a
        or a
        jp m,.free
        rrca                    ; au repos : 48 a gauche, 52 a droite
        and 2
        ld c,a
.free:  ld a,c
        and 2
        ld c,a                  ; C : 0 gauche, 2 droite
        push hl
        call BESIDE
        pop hl
        jr z,BOOM
        TICK
        ld a,(PAR)
        or a
        jr nz,.rest
        ld de,-32
        add hl,de
        ld a,(hl)
        or a
        jr z,.up
        ld de,32
        add hl,de
        call .side
        ret z
        ld a,c
        xor 2
        ld c,a
        call .side
        ret z
.rest:  ld a,c
        add a,a
        add a,GASL
        ld (hl),a
        ret
.up:    ld a,c
        add a,MGAS
        ld (hl),a
        ld de,32
        add hl,de
        ld (hl),0
        ret
.side:  ld a,c                  ; Z s'il a pu glisser
        or a
        jr z,.l
        inc hl
        ld a,(hl)
        or a
        dec hl
        ret nz
        inc hl
        ld (hl),MGAS+12+2
        dec hl
        ld (hl),a
        ret
.l:     dec hl
        ld a,(hl)
        or a
        inc hl
        ret nz
        dec hl
        ld (hl),MGAS+4
        inc hl
        ld (hl),a
        ret

; Explosion autour de la case HL. Seuls l'acier et la cage resistent.
BOOM:   push hl
        push bc
        push hl
        ld hl,XBOOM
        ld a,10
        call SAY
        ld a,24
        ld (SHAKE),a
        pop hl
        ld (hl),FIRE1
        ld de,-33
        add hl,de
        ld b,3
.row:   push bc
        ld b,3
.cell:  ld a,(hl)
        cp STEEL
        jr z,.next
        cp CAGE
        jr z,.next
        cp CAGEO
        jr z,.next
        cp GASL
        jr c,.burn
        call KIND
        jr z,.burn
        dec a
        jr z,.chain
        dec a
        jr nz,.man
        push hl
        push bc
        ld bc,100H
        call SCOREUP
        pop bc
        pop hl
        jr .burn
.man:   ld (hl),FIRE1
        call KILL
        jr .next
.chain: ld (hl),GASX
        jr .next
.burn:  ld (hl),FIRE1
.next:  inc hl
        djnz .cell
        TICK
        ld de,29
        add hl,de
        pop bc
        djnz .row
        pop bc
        pop hl
        ret

; Le rat longe la paroi, a sa gauche.
RATS:   rrca
        rrca
        and 3
        ld c,a                  ; C : sa direction
        push hl
        call BESIDE
        pop hl
        jr nz,.go
        push hl
        ld hl,(MPOS)            ; il mord
        ld (hl),HELMET
        call KILL
        pop hl
.stay:  ld a,c
        add a,a
        add a,a
        add a,RAT
        ld (hl),a
        ret
.go:
        TICK
        inc c                   ; a gauche, devant, a droite, derriere
        call .try
        ret z
        dec c
        call .try
        ret z
        dec c
        call .try
        ret z
        dec c
        call .try
        ret z
        inc c
        inc c
        ld a,c
        and 3
        ld c,a
        jr .stay
.try:   ld a,c
        push hl
        call STEP
        ld a,(hl)
        or a
        jr nz,.no
        ld a,c
        and 3
        add a,a
        add a,a
        add a,MRAT
        ld d,a
        ld a,(PAR)
        or d
        ld (hl),a
        pop hl
        xor a
        ld (hl),a
        ret
.no:    pop hl
        ret

; HL avance d'une case dans la direction A. Garde BC.
STEP:   and 3
        jr z,.up
        dec a
        jr z,.left
        dec a
        jr z,.down
        inc hl
        ret
.left:  dec hl
        ret
.up:    ld de,-32
        add hl,de
        ret
.down:  ld de,32
        add hl,de
        ret

; L'eau : vers le bas, sinon des deux cotes. Elle noie le mineur.
FLOWS:  ld a,(FLOWF)
        or a
        ret z
        ld de,32
        add hl,de
        ld a,(hl)
        or a
        call z,.wet
        call nz,.drown
        push af
        or a
        ld de,32
        sbc hl,de
        pop af
        ret z                   ; elle a coule vers le bas
        dec hl
        ld a,(hl)
        or a
        call z,.wet
        call nz,.drown
        inc hl
        inc hl
        ld a,(hl)
        or a
        call z,.wet
        call nz,.drown
        dec hl
        ret
.wet:   ld (hl),WATERN
        push hl
        ld hl,XDRIP
        ld a,2
        call SAY
        pop hl
        xor a
        ret
.drown: ex de,hl
        ld hl,(MPOS)
        or a
        sbc hl,de
        ex de,hl
        ret nz
        ld (hl),WATERN
        call KILL
        xor a
        ret

; ======================================================================
; LE MINEUR
; ======================================================================
MINE:   ld (MPOS),hl
        ld a,(DONE)
        or a
        jr nz,.stand
        push bc
        push hl
        call INPUT
        pop hl
        ld e,c
        pop bc
        ld c,a                  ; C : direction, E : espace
        inc a
        jr z,.idle
        ld a,c                  ; il se tourne
        rra
        jr nc,.face
        rra
        ld a,0
        rla
        ld (FACE),a             ; 1 vers la droite
.face:  ld a,e
        or a
        jp nz,.reach
        ld (ACTED),a
        push hl
        ld a,c
        call STEP
        ld a,(hl)
        or a
        jr z,.go
        cp EARTH
        jr z,.dig
        cp LAMP
        jr z,.lamp
        cp ROCK
        jr z,.push
        cp CAGEO
        jr z,.exit
        and 0F0H
        cp MLAMP                ; une lampe qui tombe se rattrape
        jr z,.lamp
        pop hl
.idle:  xor a
        ld (PUSHC),a
        ld a,e
        or a
        jr nz,.stand
        ld (ACTED),a
.stand: ld (hl),MINER
        ret
.exit:  ld a,6
        ld (DONE),a
        jr .go
.dig:   push hl
        ld hl,XDIG
        ld a,1
        call SAY
        pop hl
        jr .go
.lamp:  call TAKE
.go:    ld a,c
        add a,a
        add a,a
        add a,MMINER
        ld d,a
        ld a,(PAR)
        or d
        ld (hl),a
        ld (MPOS),hl
        pop hl
        xor a
        ld (hl),a
        ld (PUSHC),a
        ret
.push:  bit 0,c                 ; seulement de cote
        jr z,.no
        push hl
        ld a,c
        call STEP
        ld a,(hl)
        or a
        jr nz,.jam
        ld a,(PUSHC)
        inc a
        ld (PUSHC),a
        cp PUSHES
        jr c,.wait
        ld a,c
        add a,a
        add a,a
        add a,MROCK
        ld d,a
        ld a,(PAR)
        or d
        ld (hl),a
        ld hl,XPUSH
        ld a,2
        call SAY
        pop hl
        jr .go
.jam:   xor a
        ld (PUSHC),a
.wait:  pop hl
        pop hl
        jr .stand
.no:    pop hl
        jr .idle

; Espace : agir sans avancer, une fois par appui.
.reach: ld (hl),MINER
        xor a
        ld (PUSHC),a
        ld a,(ACTED)
        dec a
        cp c
        ret z
        ld a,c
        inc a
        ld (ACTED),a
        push hl
        ld a,c
        call STEP
        ld a,(hl)
        or a
        jr z,.prop
        cp EARTH
        jr z,.hole
        cp PROP
        jr z,.back
        cp LAMP
        jr z,.grab
        and 0F0H
        cp MLAMP
        jr nz,.done
.grab:  call TAKE
        ld (hl),0
.done:  pop hl
        ret
.hole:  ld (hl),0
        ld hl,XDIG
        ld a,1
        jr .say
.prop:  ld a,(PROPS)
        or a
        jr z,.done
        dec a
        ld (hl),PROP
        jr .count
.back:  ld (hl),0
        ld a,(PROPS)
        inc a
.count: ld (PROPS),a
        push bc
        ld hl,VIDEO+31
        add a,'0'
        ld (hl),a
        pop bc
        ld hl,XPROP
        ld a,5
.say:   call SAY
        pop hl
        ret

; Une lampe de plus. Rend BC et HL.
TAKE:   push hl
        push bc
        ld hl,HAVE
        inc (hl)
        ld a,(QUOTA)
        cp (hl)
        ld bc,50H
        jr nc,.worth
        ld bc,100H              ; au-dela du compte
.worth: push af
        call SCOREUP
        pop af
        ld hl,XLAMP
        ld a,6
        jr nz,.say
        ld hl,(CAGEAT)
        ld (hl),CAGEO
        ld hl,XOPEN
        ld a,8
.say:   call SAY
        TICK
        ld hl,VIDEO+17
        ld a,(HAVE)
        call PUT2
        pop bc
        pop hl
        ret

; ======================================================================
; AFFICHAGE
; ======================================================================
; La vue suit le mineur, sauf dans une zone au centre.
CAMERA: ld hl,(MPOS)
        ld a,h
        or l
        ret z
        ld a,l
        and 31
        add a,a
        add a,a
        ld d,a                  ; D : sa place, en caracteres
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h                  ; (MAP + 32 y) x 8 : l'octet fort donne y
        sub 0C8H
        add a,a
        ld e,a                  ; E : en rangees
        ld hl,CX
        ld a,d
        sub (hl)
        jr c,.west
        cp 37
        jr c,.w
        ld a,(hl)
        cp 64
        jr nc,.y
        inc (hl)
        jr .y
.w:     cp 24
        jr nc,.y
.west:  ld a,(hl)
        or a
        jr z,.y
        dec (hl)
.y:     ld a,(PHASE)
        rra
        ret c
        ld hl,CY
        ld a,e
        sub (hl)
        jr c,.north
        cp 9
        jr c,.n
        ld a,(hl)
        cp 40-ROWS
        ret nc
        inc (hl)
        ret
.n:     cp 4
        ret nc
.north: ld a,(hl)
        or a
        ret z
        dec (hl)
        ret

; La vue va d'un coup sur le mineur.
SNAP:   xor a
        ld (PHASE),a
        ld b,64
.l:     push bc
        call CAMERA
        pop bc
        djnz .l
        ret

; Les cases visibles, au repos, dans BUF : 17 colonnes, 14 rangees.
RENDER: ld a,(CY)
        ld b,a
        srl a
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,(CX)
        rrca
        rrca
        and 31
        add a,l
        ld l,a
        ld de,MAP
        add hl,de
        ld (CORNER),hl
        push hl
        pop ix
        ld h,TOP/256
        ld de,VIEW
        ld a,b
        rra
        jr nc,.go
        inc h
        ld de,VIEW+128
.go:    ld a,ROWS
.row:   ld (COUNT),a
        TICK
        ld l,(ix+0)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+1)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+2)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+3)
        ldi
        ldi
        ldi
        ldi
        TICK
        ld l,(ix+4)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+5)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+6)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+7)
        ldi
        ldi
        ldi
        ldi
        TICK
        ld l,(ix+8)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+9)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+10)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+11)
        ldi
        ldi
        ldi
        ldi
        TICK
        ld l,(ix+12)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+13)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+14)
        ldi
        ldi
        ldi
        ldi
        ld l,(ix+15)
        ldi
        ldi
        ldi
        ldi
        TICK
        ld l,(ix+16)
        ldi
        ldi
        ldi
        ldi
        ld a,h
        xor 1
        ld h,a
        rra
        jr c,.same              ; vient de passer a la moitie basse
        ld bc,32
        add ix,bc
.same:  ex de,hl
        ld bc,60
        add hl,bc
        ex de,hl
        ld a,(COUNT)
        dec a
        jp nz,.row
        ret

; Ce qui bouge, par-dessus.
OVERLAY: ld hl,(CORNER)
        ld a,l                  ; rangee du puits
        and 0E0H
        ld e,a
        ld d,h
        ex de,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        sub 0C8H
        ld (ROWN),a
        ex de,hl
        ld de,VIEW
        ld a,(CY)
        and 1
        add a,ROWS/2
        ld b,a
.row:   ld (ROWAT),de
        push bc
        ld (LEFT),hl
        REPT 6
        ld a,(hl)
        add a,a
        call c,OBJECT
        inc hl
        ENDR
        TICK
        REPT 6
        ld a,(hl)
        add a,a
        call c,OBJECT
        inc hl
        ENDR
        REPT 5
        ld a,(hl)
        add a,a
        call c,OBJECT
        inc hl
        ENDR
        TICK
        ld de,15
        add hl,de
        ex de,hl
        ld hl,(ROWAT)
        inc h                   ; deux rangees de 128
        ex de,hl
        ld a,(ROWN)
        inc a
        ld (ROWN),a
        pop bc
        dec b
        jp nz,.row
        ret

; L'objet de la case HL, a l'endroit ou il en est de sa course.
OBJECT: push hl
        ld c,(hl)
        ld de,(LEFT)
        or a
        sbc hl,de
        add hl,hl
        add hl,hl
        ld de,(ROWAT)
        add hl,de
        ex de,hl                ; DE : la place finale
        ld a,c
        rrca
        rrca
        and 3
        ld b,a                  ; B : direction
        ld a,(ROWN)
        bit 0,b
        jr nz,.band
        dec b                   ; d'ou il vient : une rangee plus bas ou plus haut
        sub b
        inc b
.band:  ld l,a                  ; quand il est parti
        ld h,0
        push de
        ld de,FIFTH
        add hl,de
        pop de
        ld a,(PAR)
        xor c
        and 1
        add a,a
        add a,a
        ld h,a
        ld a,(PHASE)
        add a,h
        sub (hl)
        ld l,a                  ; L : son age en images
        ld a,b
        or a
        jr z,.up
        dec a
        jr z,.left
        dec a
        jr z,.down
        ld a,3                  ; vers la droite : encore 3 - age a faire
        sub l
        jr c,.at
        ld l,a
        ld a,e
        sub l
        ld e,a
        jr .at
.left:  ld a,3
        sub l
        jr c,.at
        add a,e
        ld e,a
        jr .at
.up:    ld a,l
        cp 2
        jr nc,.at
        ld hl,128
        add hl,de
        ex de,hl
        jr .at
.down:  ld a,l
        cp 2
        jr nc,.at
        ld hl,-128
        add hl,de
        ex de,hl
.at:
        TICK
        ld a,c
        and 70H
        ld l,ROCK
        jr z,.draw
        ld l,LAMP
        cp 20H
        jr c,.draw
        ld l,GASL
        jr z,.draw
        cp 30H
        jr z,.rat
        ld a,(FACE)
        xor 1
        add a,a
        ld l,a
        ld a,(PAR)
        add a,l
        add a,a
        add a,a
        add a,WALKR
        ld l,a
        jr .draw
.rat:   ld a,c
        and 12
        add a,RAT
        ld l,a
.draw:  ld h,TOP/256
        push hl
        ldi
        ldi
        ldi
        ldi
        ld hl,124
        add hl,de
        ex de,hl
        pop hl
        inc h
        ldi
        ldi
        ldi
        ldi
        pop hl
        ret

BLIT:   ld a,(CY)
        rra
        ld hl,VIEW
        jr nc,.x
        ld hl,VIEW+128
.x:     ld a,(CX)
        and 3
        add a,l
        ld l,a
        ld de,VIDEO+64
        ld a,(SHAKE)            ; l'explosion fait trembler la mine
        or a
        jr z,.calm
        dec a
        ld (SHAKE),a
        bit 1,a
        jr z,.calm
        inc hl
.calm:  ld a,(SHOWN)
.row:   ld (COUNT),a
        COPY16
        COPY16
        COPY16
        COPY16
        ld bc,64
        add hl,bc
        STIR
        ld a,(COUNT)
        dec a
        jp nz,.row
        ret

; Un dessin par image change d'aspect : lampe, grisou, eau, cage ouverte.
ANIMATE: ld a,(PHASE)
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,MOVIE
        add hl,de
        ld a,(TICKN)
        and (hl)                ; quel temps ?
        inc hl
        ld c,(hl)               ; octet de la case
        inc hl
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        jr z,.first
        ld de,8
        add hl,de
.first: ld a,c
        call SETTILE
        ld a,c
        cp GASL
        ret nz
        ld de,-8
        add hl,de
        add a,4                 ; le grisou qui va a droite

; Les huit octets HL deviennent le dessin de la case A. HL avance.
SETTILE: push bc
        ld e,a
        ld d,TOP/256
        ld b,2
.half:  push de
        REPT 4
        ld a,(hl)
        ld (de),a
        inc hl
        inc e
        ENDR
        pop de
        inc d
        djnz .half
        pop bc
        ld a,e
        ret

; Les pages de dessins. La moitie haute de chacune reste noire.
TILEPAGES: ld hl,TOP
        ld de,TOP+1
        ld bc,511
        ld (hl),80H
        ldir
        ld hl,TILES
        ld a,0
.l:     push af
        call SETTILE
        pop af
        add a,4
        cp (TILEEND-TILES)/2
        jr c,.l
        ret

SCREEN: ld hl,VIDEO
        ld de,VIDEO+1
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

; Hasard : A, sur 65535 valeurs. Le trace des puits en depend.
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

; Nombre A : trois chiffres s'il le faut, sinon deux.
PUT3:   cp 100
        jr c,PUT2
        ld (hl),'1'
        inc hl
        sub 100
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
        ld hl,VIDEO+40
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
        ld (VIDEO+53),a
        ret

HUD:    ld ix,PANELS
        call WORDS
        ld hl,VIDEO+6
        ld a,(LEVEL)
        call PUT2
        ld hl,VIDEO+17
        ld a,(HAVE)
        call PUT2
        inc hl
        ld a,(QUOTA)
        call PUT2
        ld a,(PROPS)
        add a,'0'
        ld (VIDEO+31),a
        ld hl,VIDEO+40
        ld de,SCORE+2
        call PUT6
        call HUDLIVES
        ld a,(AIR)              ; la jauge
        srl a
        ld b,a
        ld hl,VIDEO+15*64+4
.air:   ld (hl),0BFH
        inc hl
        djnz .air
        ret nc                  ; 120 : la jauge touche le bord
        ld (hl),95H
        ret

; ======================================================================
; LE TRACE D'UN PUITS
; ======================================================================
; En tete : air, lampes a rapporter, etais, temps entre deux poussees d'eau,
; graine du hasard, fond, puis trois seuils : rocher, lampe, vide. Ensuite le
; nom, le conseil et les retouches, voir puits.py.
BUILD:  ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld a,(LEVEL)
        dec a
        ld e,a
        ld d,0
        ld hl,SHAFTS
        add hl,de
        add hl,de
        ld a,(hl)
        inc hl
        ld h,(hl)
        ld l,a
        ld de,HEAD
        ld bc,10
        ldir
        ld (NAMEAT),hl
        xor a                   ; passe le nom et le conseil
        ld bc,200
        cpir
        cpir
        push hl
        ld a,(ROUND)            ; a chaque tour de la mine, moins d'air
        ld b,a
        inc b
        ld a,(HEAD)
        jr .thin
.less:  ld c,a
        srl c
        srl c
        srl c
        sub c
.thin:  djnz .less
        ld (AIR),a
        ld a,SECOND
        ld (AIRC),a
        ld a,(FLOWN)
        ld (FLOWC),a
        ld a,1
        ld (FACE),a
        ld hl,(SEEDAT)
        ld (SEED),hl
        ld hl,MAP
        ld c,20
.row:   ld b,32
.cell:  ld (hl),STEEL
        ld a,c                  ; le bord
        cp 20
        jr z,.next
        dec a
        jr z,.next
        ld a,b
        cp 32
        jr z,.next
        dec a
        jr z,.next
        call RND
        ex de,hl
        ld hl,(CHANCE)
        ld h,a                  ; H : le tirage, L : le seuil des rochers
        cp l
        ld a,ROCK
        jr c,.put
        ld a,(CHANCE+1)
        dec a
        cp h
        ld a,LAMP
        jr nc,.put
        ld a,(CHANCE+2)
        dec a
        cp h
        ld a,0
        jr nc,.put
        ld a,(GROUND)
.put:   ex de,hl
        ld (hl),a
.next:  inc hl
        djnz .cell
        dec c
        jr nz,.row

        pop de                  ; les retouches
.edit:  ld a,(de)
        inc de
        cp 0FFH
        jp z,.find
        ld c,a
        and 3
        jr z,.spots
        dec a
        jr z,.rect
; Un plan : largeur, hauteur, deux cases par octet.
        call .place
        ld a,(de)
        inc de
        ld b,a                  ; largeur
        ld a,(de)
        inc de
        ld c,a                  ; hauteur
.line:  push bc
        push hl
.pair:  ld a,(de)
        rrca
        rrca
        rrca
        rrca
        call .code
        djnz .second
        inc de
        jr .eol
.second: ld a,(de)
        inc de
        call .code
        djnz .pair
.eol:   pop hl
        ld bc,32
        add hl,bc
        pop bc
        dec c
        jr nz,.line
        jp .edit
.code:  and 15
        cp 15
        jr z,.skip
        push hl
        ld hl,PLANS
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        pop hl
        ld (hl),a
.skip:  inc hl
        ret
; Des cases une a une : nombre, places.
.spots: ld a,(de)
        inc de
        ld b,a
.spot:  call .place
        ld (hl),c
        djnz .spot
        jp .edit
; Un rectangle : place, largeur, hauteur.
.rect:  dec c
        call .place
        ld a,(de)
        inc de
        ld b,a
        ld a,(de)
        inc de
.r1:    push af
        push bc
        push hl
.r2:    ld (hl),c
        inc hl
        djnz .r2
        pop hl
        ld bc,32
        add hl,bc
        pop bc
        pop af
        dec a
        jr nz,.r1
        jp .edit
.place: ld a,(de)               ; colonne, rangee -> HL
        inc de
        push af
        ld a,(de)
        inc de
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        pop af
        or l
        ld l,a
        ld a,h
        add a,MAP/256
        ld h,a
        ret

.find:  ld hl,MAP
        ld bc,640
        ld a,MINER
        cpir
        dec hl
        ld (MPOS),hl
        ld hl,MAP
        ld bc,640
        ld a,CAGE
        cpir
        dec hl
        ld (CAGEAT),hl
        ret

; ======================================================================
; PAGES
; ======================================================================
; Avant la descente : le nom du puits, un conseil, ce qu'il faut rapporter.
CARD:   call SCREEN
        ld ix,CARDW
        call WORDS
        ld hl,VIDEO+3*64+34
        ld a,(LEVEL)
        call PUT2
        ld hl,VIDEO+9*64+33
        ld a,(QUOTA)
        call PUT2
        ld hl,VIDEO+10*64+33
        ld a,(PROPS)
        call PUT2
        ld hl,VIDEO+11*64+33
        ld a,(AIR)
        call PUT3
        ld de,(NAMEAT)
        ld b,5
        call CENTRE
        ld b,7
        call CENTRE
        ld hl,JCARD
        call PLAYALL
        ld a,50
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

; Tous les puits sont vides.
FINALE: ld a,(DEMO)
        or a
        ret nz
        call SCREEN
        ld ix,ENDW
        call WORDS
        ld de,VIDEO+11*64+8     ; les lampes, bien rangees
        ld b,12
.lamp:  push bc
        ld l,LAMP
        call PICTURE
        ld hl,-64
        add hl,de
        ex de,hl
        pop bc
        djnz .lamp
        ld hl,JEND
        call PLAYALL
        ld a,60
        jp FREEZE

DRAWTITLE: call SCREEN
        ld hl,LOGO
        ld de,VIDEO+64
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
SHOWFIRST: ld hl,VIDEO+13*64+29
        ld a,(FIRST)
        call PUT2
; Les dessins de la page de titre, animes.
SPARKLE: ld hl,TICKN
        inc (hl)
        ld b,4
.anim:  push bc
        ld a,b
        dec a
        ld (PHASE),a
        call ANIMATE
        pop bc
        djnz .anim
        ld hl,CREW
        ld b,4
.l:     push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld a,(hl)
        inc hl
        push hl
        ld l,a
        call PICTURE
        pop hl
        pop bc
        djnz .l
        xor a
        ld (PHASE),a
        ret

; Le dessin de la case L, a l'ecran en DE.
PICTURE: ld h,TOP/256
        push hl
        ld bc,4
        ldir
        ld hl,60
        add hl,de
        ex de,hl
        pop hl
        inc h
        ld bc,4
        ldir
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
.end:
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
BANDS:  DW MAP,MAP+160,MAP+320,MAP+480
FIFTH:  DB 0,0,0,0,0,1,1,1,1,1,2,2,2,2,2,3,3,3,3,3,3
; Les seize signes d'un plan ; le dernier laisse la case comme elle est.
PLANS:  DB 0,EARTH,WALL,STEEL,PROP,CAGE,ROCK,LAMP,WATER,GASL,GASR,RAT,RAT+4,RAT+12,MINER
; Dessins animes, un par image : temps, case, les deux dessins.
MOVIE:  DB 4,LAMP
        DW MLAMPS
        DB 1,GASL
        DW MGASES
        DB 2,WATER
        DW MWATERS
        DB 2,CAGEO
        DW MCAGES

; Les dessins, 8 points sur 6, dans l'ordre des cases.
TILES:  SEMI "........","........","........"  ; vide
        SEMI "........","........","........"
        SEMI "X...X...","..X...X.","X...X..."  ; terre
        SEMI "..X...X.","X...X...","..X...X."
        SEMI "XXXXXXX.","XXXXXXX.","........"  ; maconnerie
        SEMI "XXX.XXXX","XXX.XXXX","........"
        SEMI "XXXXXXXX","X.X..X.X","X..XX..X"  ; acier
        SEMI "X..XX..X","X.X..X.X","XXXXXXXX"
        SEMI "XXXXXXXX",".X.XX.X.","..XXXX.."  ; etai
        SEMI "...XX...","...XX...","..XXXX.."
        SEMI "XXXXXXXX","X.X..X.X","X.X..X.X"  ; cage fermee
        SEMI "X.X..X.X","X.X..X.X","XXXXXXXX"
        SEMI "XXXXXXXX","X......X","X..XX..X"  ; cage ouverte
        SEMI "X.XXXX.X","X..XX..X","X..XX..X"
        SEMI "........","........","........"  ; casque du mineur
        SEMI "..XXX...",".XXXXX..","XXXXXXX."
        SEMI "........",".XXXXXX.","XX.XXXXX"  ; rocher
        SEMI "X.XXXXXX","XXXXXXXX",".XXXXXX."
        SEMI "...XX...","..X..X..",".XXXXXX."  ; lampe
        SEMI "..X..X..","..XXXX..",".XXXXXX."
        SEMI ".XX..XX.","X..XX..X","........"  ; eau
        SEMI ".XX..XX.","X..XX..X","........"
        SEMI ".XX..XX.","X..XX..X","........"  ; eau fraiche
        SEMI ".XX..XX.","X..XX..X","........"
        SEMI "..XX.XX.",".X..X..X","X.X....X"  ; grisou
        SEMI "X...X..X",".X..X.X.","..XX.X.."
        SEMI "..XX.XX.",".X..X..X","X.X....X"
        SEMI "X...X..X",".X..X.X.","..XX.X.."
        SEMI ".X.XX.X.","X..XX..X",".XX..XX."  ; grisou qui va sauter
        SEMI ".XX..XX.","X..XX..X",".X.XX.X."
        SEMI "X..XX..X",".XXXXXX.","XXXXXXXX"  ; feu
        SEMI "XXXXXXXX",".XXXXXX.","X..XX..X"
        SEMI ".X.XX..X","X.XX.XX.",".XX..XX."
        SEMI "XX.XX.X.",".XX.XX.X","X..X..X."
        SEMI "..X...X.","X....X..","...X...X"
        SEMI ".X....X.","...X....","X....X.X"
        SEMI "........","........","........"
        SEMI "........","........","........"
        SEMI "........","........","........"
        SEMI "........","........","........"
        SEMI "...XX...","..XXXX..","..XXXX.."  ; rat : haut, gauche, bas, droite
        SEMI "..XXXX..","...X....","....X..."
        SEMI "........","........",".X......"
        SEMI "XXXXXX.X",".XXXXXX.","..X..X.."
        SEMI "...X....","....X...","..XXXX.."
        SEMI "..XXXX..","..XXXX..","...XX..."
        SEMI "........","........","......X."
        SEMI "X.XXXXXX",".XXXXXX.","..X..X.."
        SEMI "..XXXX..","XXXXXXXX","..X..X.."  ; mineur de face
        SEMI "XXXXXXXX","..XXXX..",".XX..XX."
        SEMI "..XXXX..",".XXXXXXX","..XX.X.."  ; il marche a droite, a gauche
        SEMI ".XXXXXXX","..XXXX..",".XX..XX."
        SEMI "..XXXX..",".XXXXXXX","..XX.X.."
        SEMI ".XXXXXX.","..XXXX..","...XX..."
        SEMI "..XXXX..","XXXXXXX.","..X.XX.."
        SEMI "XXXXXXX.","..XXXX..",".XX..XX."
        SEMI "..XXXX..","XXXXXXX.","..X.XX.."
        SEMI ".XXXXXX.","..XXXX..","...XX..."
TILEEND:
MLAMPS: SEMI "...XX...","..X..X..",".XXXXXX."
        SEMI "..X..X..","..XXXX..",".XXXXXX."
        SEMI "...XX...","..X..X..",".XXXXXX."
        SEMI "..XXXX..","..X..X..",".XXXXXX."
MGASES: SEMI "..XX.XX.",".X..X..X","X.X....X"
        SEMI "X...X..X",".X..X.X.","..XX.X.."
        SEMI ".XX.XX..","X..X..X.","X....X.X"
        SEMI "X..X...X",".X.X..X.","..X.XX.."
MWATERS:SEMI ".XX..XX.","X..XX..X","........"
        SEMI ".XX..XX.","X..XX..X","........"
        SEMI "X..XX..X",".XX..XX.","........"
        SEMI "X..XX..X",".XX..XX.","........"
MCAGES: SEMI "XXXXXXXX","X......X","X..XX..X"
        SEMI "X.XXXX.X","X..XX..X","X..XX..X"
        SEMI "XXXXXXXX","X......X","X......X"
        SEMI "X......X","X......X","X......X"

; Page de titre : place et dessin.
CREW:   DW VIDEO+5*64+2
        DB LAMP
        DW VIDEO+7*64+6
        DB ROCK
        DW VIDEO+9*64+2
        DB GASL
        DW VIDEO+11*64+6
        DB PROP
LOGO:
        SEMI "........XXXXX....XXXX...XXXXXX...XXXXXXXX.........XXXX...XX....XX.........XXXXX..XXXXXX...XXXX..XXXXXX....XXXX...XX....XX.......",".......XXXXXXX..XXXXXX..XXXXXXX..XXXXXXXX........XXXXXX..XX....XX........XXXXXXX.XXXXXXX..XXXX.XXXXXXXX..XXXXXX..XX....XX.......","......XX.......XX....XX.XX....XX.XX.............XX....XX.XX....XX.......XX.......XX....XX..XX..XX.......XX....XX.XX....XX......."
        SEMI "......XX.......XX....XX.XX....XX.XX.............XX....XX.XX....XX.......XX.......XX....XX..XX..XX.......XX....XX.XX....XX.......","......XX..XXXX.XXXXXXXX.XXXXXXX..XXXXXX.........XXXXXXXX.XX....XX.......XX..XXXX.XXXXXXX...XX...XXXXXX..XX....XX.XX....XX.......","......XX..XXXX.XXXXXXXX.XXXXXX...XX.............XXXXXXXX.XX....XX.......XX..XXXX.XXXXXX....XX........XX.XX....XX.XX....XX......."
        SEMI "......XX....XX.XX....XX.XX..XX...XX.............XX....XX.XX....XX.......XX....XX.XX..XX....XX........XX.XX....XX.XX....XX.......",".......XXXXXXX.XX....XX.XX...XX..XXXXXXXX.......XX....XX..XXXXXX.........XXXXXXX.XX...XX..XXXX.XXXXXXXX..XXXXXX...XXXXXX........","........XXXXX..XX....XX.XX....XX.XXXXXXXX.......XX....XX...XXXX...........XXXXX..XX....XX.XXXX..XXXXXX....XXXX.....XXXX........."
PANELS: DW VIDEO,TSHAFT
        DW VIDEO+10,TLAMPS
        DW VIDEO+19,TSLASH
        DW VIDEO+25,TPROPS
        DW VIDEO+34,TSCORE
        DW VIDEO+48,TLIVES
        DW VIDEO+15*64,TAIR
        DW 0
CARDW:  DW VIDEO+3*64+28,TSHAFT
        DW VIDEO+9*64+25,TLAMPS
        DW VIDEO+10*64+25,TPROPS
        DW VIDEO+11*64+25,TAIR
        DW 0
TITLEW: DW VIDEO+4,TSCORE
        DW VIDEO+50,TBEST
        DW VIDEO+5*64+13,TT1
        DW VIDEO+6*64+13,TT2
        DW VIDEO+7*64+13,TT3
        DW VIDEO+8*64+13,TT4
        DW VIDEO+9*64+13,TT5
        DW VIDEO+10*64+13,TT6
        DW VIDEO+11*64+13,TT7
        DW VIDEO+12*64+13,TT8
        DW VIDEO+13*64+13,TSTART
        DW VIDEO+15*64+1,TKEYS
        DW 0
ENDW:   DW VIDEO+5*64+19,TEND1
        DW VIDEO+7*64+13,TEND2
        DW VIDEO+9*64+15,TEND3
        DW 0
TSHAFT: DB "PUITS",0
TLAMPS: DB "LAMPES",0
TSLASH: DB "/",0
TPROPS: DB "ETAIS",0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TLIVES: DB "VIES",0
TAIR:   DB "AIR",0
TT1:    DB "LES LAMPES PERDUES. RAPPORTEZ-EN ASSEZ,",0
TT2:    DB "ET LA CAGE S'OUVRE POUR REMONTER.",0
TT3:    DB "LES ROCHERS TOMBENT ET ROULENT.",0
TT4:    DB "ON PEUT LES POUSSER DE COTE.",0
TT5:    DB "LE GRISOU MONTE ET GLISSE SOUS LES VOUTES.",0
TT6:    DB "UN CHOC OU VOTRE FLAMME LE FAIT SAUTER.",0
TT7:    DB "LES ETAIS RETIENNENT TOUT. ESPACE ET FLECHE :",0
TT8:    DB "POSER, REPRENDRE, OU CREUSER SANS AVANCER.",0
TSTART: DB "DEPART :  PUITS       GAUCHE, DROITE",0
TKEYS:  DB "ESPACE POUR COMMENCER  P : PAUSE  R : RECOMMENCER  BREAK : FIN",0
TOVER:  DB " FIN DE PARTIE ",0
TPAUSE: DB "   PAUSE   ",0
TEND1:  DB "TOUS LES PUITS SONT VIDES",0
TEND2:  DB "PLUS UNE LAMPE NE MANQUE A LA LAMPISTERIE",0
TEND3:  DB "ON REDESCEND, AVEC UN PEU MOINS D'AIR",0

; Bruitages : images, pas de l'onde, bruit. FS et 1024 donnent la hauteur.
XDIG:
        DB 1
        DW 150*1024/FS
        DB 1
        DB 0
XPUSH:
        DB 1
        DW 70*1024/FS
        DB 1
        DB 1
        DW 90*1024/FS
        DB 1
        DB 1
        DW 60*1024/FS
        DB 1
        DB 0
XTHUD:
        DB 1
        DW 95*1024/FS
        DB 0
        DB 1
        DW 60*1024/FS
        DB 1
        DB 0
XCLINK:
        DB 1
        DW 880*1024/FS
        DB 0
        DB 1
        DW 1320*1024/FS
        DB 0
        DB 0
XDRIP:
        DB 1
        DW 520*1024/FS
        DB 0
        DB 1
        DW 760*1024/FS
        DB 0
        DB 0
XPROP:
        DB 1
        DW 330*1024/FS
        DB 0
        DB 1
        DW 0
        DB 0
        DB 1
        DW 220*1024/FS
        DB 0
        DB 0
XSQUEAK:
        DB 1
        DW 1500*1024/FS
        DB 0
        DB 1
        DW 1900*1024/FS
        DB 0
        DB 1
        DW 1300*1024/FS
        DB 0
        DB 2
        DW 900*1024/FS
        DB 0
        DB 0
XLAMP:
        DB 1
        DW 784*1024/FS
        DB 0
        DB 1
        DW 1047*1024/FS
        DB 0
        DB 2
        DW 1568*1024/FS
        DB 0
        DB 0
XOPEN:
        DB 2
        DW 523*1024/FS
        DB 0
        DB 2
        DW 659*1024/FS
        DB 0
        DB 2
        DW 784*1024/FS
        DB 0
        DB 2
        DW 1047*1024/FS
        DB 0
        DB 1
        DW 0
        DB 0
        DB 4
        DW 1319*1024/FS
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
XBOOM:
        DB 1
        DW 900*1024/FS
        DB 7
        DB 2
        DW 60*1024/FS
        DB 3
        DB 3
        DW 45*1024/FS
        DB 3
        DB 3
        DW 40*1024/FS
        DB 1
        DB 4
        DW 35*1024/FS
        DB 1
        DB 4
        DW 30*1024/FS
        DB 1
        DB 3
        DW 25*1024/FS
        DB 0
        DB 0
XDEATH:
        DB 2
        DW 440*1024/FS
        DB 0
        DB 2
        DW 415*1024/FS
        DB 0
        DB 2
        DW 392*1024/FS
        DB 0
        DB 2
        DW 370*1024/FS
        DB 0
        DB 2
        DW 349*1024/FS
        DB 0
        DB 2
        DW 330*1024/FS
        DB 0
        DB 2
        DW 311*1024/FS
        DB 0
        DB 2
        DW 294*1024/FS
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

; Notes a deux voix : pas de l'onde a 12 672 passages par seconde.
NE2     EQU 82.41*65536/12672
NF2     EQU 87.31*65536/12672
NG2     EQU 98.00*65536/12672
NGS2    EQU 103.83*65536/12672
NA2     EQU 110.00*65536/12672
NB2     EQU 123.47*65536/12672
NC3     EQU 130.81*65536/12672
ND3     EQU 146.83*65536/12672
NE3     EQU 164.81*65536/12672
NF3     EQU 174.61*65536/12672
NG3     EQU 196.00*65536/12672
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
; La descente commence.
JGO:
        DB 3
        DW NE4,NA2
        DB 3
        DW NA4,NA2
        DB 3
        DW NC5,NE3
        DB 3
        DW NB4,NE3
        DB 6
        DW NE4,NGS2
        DB 0
; Devant le puits.
JCARD:
        DB 4
        DW NA3,NA2
        DB 4
        DW NC4,NA2
        DB 4
        DW NE4,NE3
        DB 6
        DW ND4,NB2
        DB 2
        DW NC4,NB2
        DB 8
        DW NB3,NE2
        DB 0
; La cage remonte.
JCLEAR:
        DB 3
        DW NC4,NC3
        DB 3
        DW NE4,NC3
        DB 3
        DW NG4,NG3
        DB 3
        DW NC5,NC3
        DB 3
        DW NE5,NG3
        DB 6
        DW NG5,NC4
        DB 2
        DW 0,0
        DB 6
        DW NE5,NC3
        DB 0
; Fin de partie.
JOVER:
        DB 5
        DW NA4,NA2
        DB 5
        DW NG4,NA2
        DB 5
        DW NE4,NC3
        DB 5
        DW ND4,NB2
        DB 5
        DW NC4,NA2
        DB 5
        DW NB3,NE2
        DB 12
        DW NA3,NA2
        DB 0
; Tous les puits sont vides.
JEND:
        DB 4
        DW NC4,NC3
        DB 4
        DW NE4,NG3
        DB 4
        DW NG4,NC3
        DB 4
        DW NE4,NG3
        DB 4
        DW NF4,NF3
        DB 4
        DW NA4,NC4
        DB 4
        DW NC5,NF3
        DB 4
        DW NA4,NC4
        DB 4
        DW NG4,NG3
        DB 4
        DW NB4,ND4
        DB 4
        DW ND5,NG3
        DB 4
        DW NF5,NB3
        DB 8
        DW NE5,NC4
        DB 4
        DW NG4,NG3
        DB 10
        DW NC5,NC3
        DB 0
; Page de titre : une marche lente en la mineur. Air original. 1/20 de seconde.
TUNE:
        DB 7
        DW NE4,NA2
        DB 3
        DW NA4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NB4,NE3
        DB 7
        DW NC5,NA2
        DB 3
        DW NB4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NE4,NE3
        DB 7
        DW NF4,ND3
        DB 3
        DW NA4,NA3
        DB 5
        DW ND5,ND3
        DB 5
        DW NC5,NA3
        DB 10
        DW NB4,NE3
        DB 5
        DW NGS4,NB2
        DB 5
        DW NE4,NE3
        DB 7
        DW NE4,NA2
        DB 3
        DW NA4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NB4,NE3
        DB 7
        DW NC5,NA2
        DB 3
        DW ND5,NE3
        DB 5
        DW NE5,NA2
        DB 5
        DW NC5,NG3
        DB 7
        DW ND5,NF3
        DB 3
        DW NC5,NF3
        DB 5
        DW NB4,NE3
        DB 5
        DW NGS4,NE3
        DB 10
        DW NA4,NA2
        DB 5
        DW NA3,NE3
        DB 5
        DW 0,NA2
        DB 5
        DW NG4,NC3
        DB 5
        DW NE4,NG3
        DB 5
        DW NG4,NC3
        DB 5
        DW NC5,NG3
        DB 7
        DW NB4,NG2
        DB 3
        DW NA4,ND3
        DB 10
        DW NG4,NG2
        DB 5
        DW NF4,NF2
        DB 5
        DW NA4,NC3
        DB 5
        DW NC5,NF2
        DB 5
        DW NA4,NC3
        DB 7
        DW NG4,NC3
        DB 3
        DW NF4,NG3
        DB 10
        DW NE4,NC3
        DB 5
        DW NF4,ND3
        DB 5
        DW ND4,NA3
        DB 5
        DW NF4,ND3
        DB 5
        DW NA4,NA3
        DB 7
        DW NG4,NE3
        DB 3
        DW NE4,NB2
        DB 10
        DW NB3,NE3
        DB 7
        DW NE4,NA2
        DB 3
        DW NA4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NB4,NE3
        DB 7
        DW NC5,NA2
        DB 3
        DW NB4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NE4,NE3
        DB 7
        DW NF4,ND3
        DB 3
        DW NA4,NA3
        DB 5
        DW ND5,ND3
        DB 5
        DW NC5,NA3
        DB 10
        DW NB4,NE3
        DB 5
        DW NGS4,NB2
        DB 5
        DW NE4,NE3
        DB 7
        DW NE4,NA2
        DB 3
        DW NA4,NE3
        DB 5
        DW NA4,NA2
        DB 5
        DW NB4,NE3
        DB 7
        DW NC5,NA2
        DB 3
        DW ND5,NE3
        DB 5
        DW NE5,NA2
        DB 5
        DW NC5,NG3
        DB 7
        DW ND5,NF3
        DB 3
        DW NC5,NF3
        DB 5
        DW NB4,NE3
        DB 5
        DW NGS4,NE3
        DB 10
        DW NA4,NA2
        DB 5
        DW NA3,NE3
        DB 5
        DW 0,NA2
        DB 12
        DW 0,0
        DB 0

        INCLUDE puits.asm
        INCLUDE demo.asm

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
; Remis a zero a chaque essai.
ZEROS:
PHASE:  DS 1                    ; image du temps en cours, de 0 a 3
TICKN:  DS 1
PAR:    DS 1                    ; sa parite
DIED:   DS 1                    ; images avant la fin de l'essai
DONE:   DS 1                    ; images avant la remontee
HAVE:   DS 1                    ; lampes ramassees
PUSHC:  DS 1
ACTED:  DS 1                    ; direction deja servie par Espace
SHAKE:  DS 1
CX:     DS 1                    ; coin de la vue, en caracteres
CY:     DS 1
FLOWF:  DS 1                    ; l'eau coule pendant ce temps
TAPEN:  DS 1
ZEROE:
; En tete du puits, dans l'ordre de puits.asm.
HEAD:   DS 1
QUOTA:  DS 1
PROPS:  DS 1
FLOWN:  DS 1
SEEDAT: DS 2
GROUND: DS 1
CHANCE: DS 3
AIR:    DS 1
AIRC:   DS 1
FLOWC:  DS 1
FACE:   DS 1                    ; 1 : tourne vers la droite
MPOS:   DS 2                    ; case du mineur, 0 s'il est perdu
CAGEAT: DS 2
NAMEAT: DS 2
CORNER: DS 2                    ; premiere case visible
COUNT:  DS 1
ROWN:   DS 1
ROWAT:  DS 2
LEFT:   DS 2
SHOWN:  DS 1                    ; rangees decouvertes
EDGE:   DS 1
OLDK:   DS 1
LASTB:  DS 1
SPARE:  DS 1                    ; passages restants, pour les essais
FIRST:  DS 1                    ; puits de depart
LEVEL:  DS 1
ROUND:  DS 1                    ; tours complets de la mine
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
