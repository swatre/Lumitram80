; MECHE COURTE - jeu original pour TRS-80 Model I, 16 Ko, Level II
;
; Des artificiers rivaux se disputent la place du village. Chacun pose des
; marrons d'air, qui eclatent en croix. La poudre au sol porte le feu, les
; barils sautent, les caisses cachent du materiel. Le dernier debout gagne. Le
; temps ecoule, le bouquet final tombe du ciel.
; Seul : fleches, Espace ou ENTER pour poser. A deux : fleches et ENTER, contre
; E S D F et Espace. P : pause. M : musique. BREAK : fin.
; Sans joueur, la machine joue seule au bout de deux minutes.
;
; Assembler : python jeux/outils/asm80.py jeux/meche/meche.asm MECHE
;
; PRINCIPES
; - La place fait 15 cases sur 7. Une case vaut 8 points sur 6, soit 4
;   caracteres sur 2. Son numero est rangee x 16 + colonne, a partir de 1 :
;   11H en haut a gauche, 7FH en bas a droite. Autour, tout est bloc.
; - MAP dit ce qu'il y a dans chaque case, FIRES combien de temps elle brule.
; - Un artificier va d'une case a une autre : FT la case quittee, FD l'ecart
;   vers la suivante, FP son avance, en 256es.
; - BUF garde la place sans les personnages. A chaque image ils y sont
;   dessines, BUF est copie a l'ecran, puis ERASE rend ce qu'ils cachaient.
; - Les rivaux reflechissent pendant le temps qui reste a chaque image, l'un
;   apres l'autre, par petites etapes : voir THINK.
; - La macro TICK, semee partout a intervalles a peu pres egaux, fait avancer
;   l'onde sonore ET compte le temps, comme dans LA NUEE.
; - Registres reserves a TICK : HL' phase, DE' pas, C' masque, B' passages.
; - Le hasard ne depend que de SEED.

VIDEO   EQU 3C00H
KEYS    EQU 3840H           ; ENTER, BREAK, fleches, Espace
KEYE    EQU 3801H           ; D, E, F
KEYP    EQU 3804H           ; P et S
KEYM    EQU 3802H           ; M
ANYKEY  EQU 387FH           ; toutes les rangees, sauf SHIFT
; De 4000 a 51FF : la memoire du BASIC, libre une fois le jeu lance.
BODIES  EQU 4000H           ; les artificiers prets a poser, voir PREPARE :
BODIES2 EQU 7A00H           ; 64 poses de 32 octets, puis 32 autres
BUF     EQU 4800H           ; image en preparation, 16 rangees de 64
MAP     EQU 4C00H           ; une page chacun : la place,
DANG    EQU 4D00H           ; dans combien de temps le feu y passe,
VISIT   EQU 4E00H           ; ce que la recherche a vu : direction x 32 + distance,
FIRES   EQU 4F00H           ; feu en cours : qui l'a mis x 16 + images
UNDO    EQU 5000H           ; ce que cachent les dessins : 15 octets, adresse
QUEUE   EQU 5090H           ; cases a voir, jusqu'a la fin de la page
REVT    EQU 5100H           ; octets retournes
VARS    EQU 7E00H
STACK   EQU 7FF0H

TICKS   EQU 180             ; passages par image
FS      EQU 5000            ; passages par seconde, mesure
STAGES  EQU 8
DEMO1   EQU 2240            ; attente avant la demonstration, environ 2 minutes
DEMO2   EQU 600             ; puis entre deux demonstrations
DEMOLEN EQU 2100            ; duree en images, soit 75 secondes

; Ce qu'il y a dans une case. A partir de 16, on ne passe pas.
FLOOR   EQU 0
POWDER  EQU 1
ITEM    EQU 2               ; six sortes : marron, portee, chaussures, meche
                            ; courte, seau d'eau, sac de poudre
FIRE    EQU 8
BLOCK   EQU 16
CRATE   EQU 17
KEG     EQU 18
SHELL   EQU 19              ; un marron
BURNT   EQU 20              ; caisse en feu
TARGET  EQU 22              ; seulement un dessin : une fusee va tomber
FUSES   EQU 10              ; trois longueurs de meche, deux dessins chacune
TILE0   EQU BUF-66              ; BUF + 128 x rangee + 4 x colonne - 66

; Un artificier.
FON     EQU 0               ; 0 absent, 1 debout, 2 touche
FT      EQU 1
FD      EQU 2
FP      EQU 3
FV      EQU 4               ; vitesse, en 256es de case par image
FSTEP   EQU 5
FMAX    EQU 6               ; marrons permis, poses
FOUT    EQU 7
FPOW    EQU 8               ; portee
FFUSE   EQU 9               ; longueur de la meche, en images
FPAIL   EQU 10              ; seau d'eau
FINV    EQU 11              ; images ou le feu ne peut rien
FBAG    EQU 12              ; poudre a semer, en cases
FWANT   EQU 13              ; ce qu'il veut : bits de la rangee KEYS
FAI     EQU 14              ; 1 : tenu par la machine
FPT     EQU 15              ; decision : pour quelle case, quoi
FPW     EQU 16
FNOGO   EQU 17              ; case ou poser serait une folie
FSKILL  EQU 18
FFACE   EQU 19
FSIZE   EQU 20

; Un marron, un baril ou une fusee.
ST      EQU 0               ; case, 0 si la place est libre
SN      EQU 1               ; images avant l'eclat, 0 pour un baril au repos
SO      EQU 2               ; qui l'a pose, 4 : personne
SP      EQU 3               ; portee
SK      EQU 4               ; 0 marron, 1 baril, 2 fusee
SE      EQU 5               ; pour THINK : echeance, bit 7 s'il faut la propager
SLOTN   EQU 22
SSIZE   EQU 6

LONGF   EQU 75              ; meches, en images
SHORTF  EQU 42
BURN    EQU 14              ; duree d'une flamme
DMAX    EQU 14              ; les rivaux ne voient pas plus loin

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

; Les artificiers, dessines d'avance : 8 dessins, 2 cotes, 2 decalages en
; largeur, 3 en hauteur. Pour chacun des 15 caracteres, un masque et un dessin.
PREPARE: ld ix,BODIES
        ld hl,LOOKS
.look:  ld (TPTR),hl
        xor a
        ld (WHO),a              ; le cote
.face:  xor a
        ld (BX),a
.odd:   ld a,5
        ld (BY),a
.line:  ld a,255
        call .half
        inc ix
        xor a
        call .half
        ld de,31
        add ix,de
        push ix
        pop hl
        ld a,h
        cp BUF/256
        jr nz,.on
        ld ix,BODIES2
.on:    ld hl,BY
        inc (hl)
        ld a,(hl)
        cp 8
        jr nz,.line
        ld hl,BX
        inc (hl)
        bit 1,(hl)
        jr z,.odd
        ld hl,WHO
        inc (hl)
        bit 1,(hl)
        jr z,.face
        ld hl,(TPTR)
        ld de,7
        add hl,de
        push ix
        pop bc
        ld a,b
        cp VARS/256
        jr nz,.look
        jr TITLE
; Sur un fond plein, le masque ; sur un fond vide, le dessin.
.half:  ld hl,BUF
        ld b,192
.fill:  ld (hl),a
        inc l
        djnz .fill
        ld hl,UNDO
        ld (UPTR),hl
        ld hl,(TPTR)
        ld bc,(BX)
        ld a,b
        ld b,c
        ld c,a
        ld a,(WHO)
        call DRAW
        push ix
        ld hl,BUF
        ld c,3
.row:   ld b,5
.char:  ld a,(hl)
        ld (ix+0),a
        inc ix
        inc ix
        inc hl
        djnz .char
        ld de,59
        add hl,de
        dec c
        jr nz,.row
        pop ix
        ret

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

; Une touche ? Espace commence, les fleches changent de jeu, une autre remet
; l'attente a zero. Sinon C vingtiemes de seconde ont passe ; au bout du
; compte, la demonstration.
WAITED: ld a,(KEYS)
        and 81H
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
        rlca                    ; droite : bit 7
        rlca
        ld a,1
        jr c,.right
        ld a,3
.right: ld hl,GAME
        add a,(hl)
        and 3
        ld (hl),a
        call SHOWGAME
        call PARADE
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
        ld (WINS),a
        ld (WINS+1),a
        ld (WINS+2),a
        ld (DUEL),a
        ld a,(DEMO)
        ld (LISTEN),a
        or a
        jr z,.play
        ld hl,WHICH             ; la demonstration change de place
        ld a,(hl)
        add a,3
        and 7
        ld (hl),a
        jr .stage
.play:  ld a,(GAME)             ; 0 et 1 : seul ; 2 et 3 : a deux
        cp 2
        jr c,.solo
        ld (DUEL),a
        call RND
        and 7
        jr .stage
.solo:  or a
        jr z,.stage
        ld a,4
.stage: ld (STAGE),a
        ld a,3
        ld (LIVES),a
        call NOKIT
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
        ld a,(DUEL)
        or a
        call z,FINALE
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
        ld a,255
        ld (HANDS),a            ; ce qui est deja enfonce ne compte pas
        ld (HANDS+3),a

; ======================================================================
; BOUCLE DU JEU
; ======================================================================
MAIN:   exx
        ld b,TICKS
        exx
        ld hl,FRAME
        inc (hl)
        call READKEYS
        call FIGHTERS
        TICK
        call SHELLS
        TICK
        call BURNING
        call TOUCH
        TICK
        call TIMERS
        call SHOW
        exx                     ; temps restant, pour les essais
        ld a,b
        exx
        ld (SPARE),a
        call SOUND
        call THINK
        call IDLE

        call DEMOKEY
        ld a,(ENDT)
        dec a
        jp z,OVER
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(KEYS)
        and 4
        jr nz,.quit
        ld a,(KEYP)             ; P, mais pas avec ENTER : sur une vraie
        and 1                   ; machine, trois touches en font naitre une
        ld b,a
        ld a,(KEYS)
        cpl
        and b
        call nz,PAUSE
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

; La manche est finie.
OVER:   ld a,(DEMO)
        or a
        jr nz,.demo
        ld a,(DUEL)
        or a
        jp nz,JUDGE
        ld a,(FIGHT+FON)
        dec a
        jr z,CLEARED
        call NOKIT              ; il perd son materiel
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
.demo:  ld a,20
        call FREEZE
        jp NEWGAME

; Seul debout : chaque seconde qui reste vaut 10 points.
CLEARED: ld hl,FIGHT+FMAX       ; il garde son materiel
        ld de,KIT
        ld bc,5
        ldir
        ld a,(FIGHT+FV)
        ld (KIT+5),a
        ld hl,JCLEAR
        call PLAYALL
.time:  ld hl,TIME
        ld a,(hl)
        or a
        jr z,.end
        dec (hl)
        ld bc,10H
        call SCOREUP
        call HUDTIME
        exx
        ld de,1300*1024/FS
        ld c,3
        exx
        ld a,TICKS/6
        call PAUSEB
        call QUIET
        ld a,TICKS/6
        call PAUSEB
        jr .time
.end:   ld a,14
        call FREEZE
        jp NEWSTAGE

; A deux : qui reste ? Trois manches gagnees font le concours.
JUDGE:  ld hl,WINS
        ld de,TWIN1
        ld a,(FIGHT+FON)
        dec a
        jr z,.won
        inc hl
        ld de,TWIN2
        ld a,(FIGHT+FSIZE+FON)
        dec a
        jr z,.won
        inc hl
        ld de,TWIN3
        ld a,(FIGHT+2*FSIZE+FON)
        dec a
        jr z,.won
        ld a,(FIGHT+3*FSIZE+FON)
        dec a
        jr z,.won
        ld de,TDRAW
        ld hl,WINX              ; un compte qui ne sert a rien
.won:   inc (hl)
        ld a,(hl)
        push af
        push hl
        push de
        call HUD
        pop de
        ld b,7
        call CENTRE
        ld hl,JCLEAR
        call PLAYALL
        ld a,30
        call FREEZE
        pop hl
        pop af
        cp 3
        jp c,NEWSTAGE
        ld a,l
        cp WINX&255
        jp z,NEWSTAGE
        ld b,9
        ld de,TCHAMP
        call CENTRE
        ld hl,JEND
        call PLAYALL
        ld a,45
        call FREEZE
        jp TITLE

; Le materiel du debut.
NOKIT:  ld hl,KIT0
        ld de,KIT
        ld bc,6
        ldir
        ret
KIT0:   DB 1,0,2,LONGF,0,32     ; FMAX a FPAIL, puis FV

; ======================================================================
; TOUCHES
; ======================================================================
READKEYS: ld a,(DEMO)
        or a
        ret nz
        ld ix,FIGHT
        ld hl,HANDS
        ld a,(DUEL)
        or a
        ld a,(KEYS)
        jr nz,.two
        bit 0,a                 ; seul : ENTER vaut Espace
        jr z,HAND
        or 80H
        jr HAND
.two:   ld b,a
        and 78H
        bit 0,b
        jr z,.one
        or 80H
.one:   call HAND
        ld ix,FIGHT+FSIZE
        ld hl,HANDS+3
        ld a,(KEYE)
        ld b,a
        and 50H                 ; D bas, F droite : les memes bits
        ld c,a
        ld a,b
        rrca
        rrca
        and 8                   ; E : haut
        or c
        ld c,a
        ld a,(KEYP)
        and 8                   ; S : gauche
        add a,a
        add a,a
        or c
        ld c,a
        ld a,(KEYS)
        and 80H
        or c
; Joueur IX, touches A. HL : touches d'avant, derniere fleche, images ou une
; fleche a peine touchee compte encore. Ce compte court des l'appui : relacher
; une fleche tenue arrete a la case suivante.
HAND:   ld b,a
        ld a,(hl)
        ld (hl),b
        cpl
        and b
        ld c,a
        inc hl
        inc hl
        ld a,(hl)
        or a
        jr z,.zero
        dec (hl)
.zero:  dec hl
        ld a,c
        and 78H
        jr z,.old
        ld (hl),a
        inc hl
        ld (hl),5
        dec hl
.old:   ld a,(hl)               ; la derniere enfoncee l'emporte
        and b
        jr nz,.dir
        ld a,b
        and 78H
        jr nz,.dir
        ld d,(hl)
        inc hl
        ld a,(hl)
        or a
        jr z,.dir
        ld a,d
.dir:   ld d,a
        ld a,c
        and 80H
        or d
        ld (ix+FWANT),a
        ret

; ======================================================================
; LES ARTIFICIERS
; ======================================================================
FIGHTERS: ld ix,FIGHT
        ld b,4
.l:     push bc
        ld a,b
        ld (WHO),a
        TICK
        ld a,(ix+FON)
        or a
        jr z,.next
        dec a
        jr nz,.hurt
        ld a,(ix+FINV)
        or a
        jr z,.go
        dec (ix+FINV)
.go:    ld a,(ix+FAI)
        or a
        call nz,OBEY
        TICK
        bit 7,(ix+FWANT)
        call nz,LAY
        call MOVE
.next:  ld de,FSIZE
        add ix,de
        pop bc
        djnz .l
        ret
.hurt:  dec (ix+FSTEP)
        jr nz,.next
        ld (ix+FON),0
        jr .next

; Un rival suit sa decision, si elle vaut pour la case ou il va.
OBEY:   ld a,(ix+FT)
        add a,(ix+FD)
        cp (ix+FPT)
        ld a,0
        jr nz,.set
        ld a,(ix+FPW)
.set:   ld (ix+FWANT),a
        ret

; Ce qu'il veut -> A ecart de case, Z s'il ne veut pas bouger.
WISH:   ld a,(ix+FWANT)
        and 78H
        ret z
        bit 3,a
        ld a,-16
        ret nz
        ld a,(ix+FWANT)
        bit 4,a
        ld a,16
        ret nz
        ld a,(ix+FWANT)
        bit 5,a
        ld a,-1
        ret nz
        ld a,1
        or a
        ret

MOVE:   ld a,(ix+FD)
        or a
        jr z,.start
        call WISH               ; demi-tour en route
        jr z,.on
        add a,(ix+FD)
        jr nz,.on
        ld a,(ix+FT)
        add a,(ix+FD)
        ld (ix+FT),a
        xor a
        sub (ix+FD)
        ld (ix+FD),a
        xor a
        sub (ix+FP)
        ld (ix+FP),a
        call TURNED
.on:    inc (ix+FSTEP)
        ld a,(ix+FP)
        add a,(ix+FV)
        ld (ix+FP),a
        ret nc
        call SOW                ; il quitte sa case
        ld a,(ix+FT)
        add a,(ix+FD)
        ld (ix+FT),a
        call PICKUP
        call TRY
        ret z
        ld (ix+FD),0
        ld (ix+FP),0
        ret
.start: ld (ix+FP),0
        call TRY
        ret nz
        jr .on

; Part vers la case voulue : Z si elle est libre.
TRY:    call WISH
        jr z,.no
        ld c,a
        add a,(ix+FT)
        ld l,a
        ld h,MAP/256
        ld a,(hl)
        cp BLOCK
        jr nc,.no
        ld (ix+FD),c
        call TURNED
        xor a
        ret
.no:    or 1
        ret

; Il regarde du cote ou il va.
TURNED: ld a,(ix+FD)
        inc a
        jr z,.left
        cp 2
        ret nz
        ld (ix+FFACE),1
        ret
.left:  ld (ix+FFACE),0
        ret

; Le sac perce : de la poudre derriere lui.
SOW:    ld a,(ix+FBAG)
        or a
        ret z
        ld l,(ix+FT)
        ld h,MAP/256
        ld a,(hl)
        or a
        ret nz
        dec (ix+FBAG)
        ld a,1
        ld (POWN),a
        ld (hl),POWDER
        jp PAINT

; Du materiel dans sa case ?
PICKUP: ld l,(ix+FT)
        ld h,MAP/256
        ld a,(hl)
        sub ITEM
        ret c
        cp 6
        ret nc
        ld (hl),FLOOR
        push af
        call PAINT
        pop af
        call .take
        ld hl,XITEM
        ld a,5
        call SAY
        ld a,(DUEL)
        ld hl,DEMO
        or (hl)
        ret nz
        ld a,(WHO)              ; le joueur seul : 50 points
        cp 4
        ret nz
        ld bc,50H
        call SCOREUP
        jp HUDKIT
.take:  or a
        jr nz,.pow
        ld a,(ix+FMAX)
        cp 4
        ret nc
        inc (ix+FMAX)
        ret
.pow:   dec a
        jr nz,.shoe
        ld a,(ix+FPOW)
        cp 6
        ret nc
        inc (ix+FPOW)
        ret
.shoe:  dec a
        jr nz,.fuse
        ld a,(ix+FV)
        cp 45
        ret nc
        add a,5
        ld (ix+FV),a
        ret
.fuse:  dec a
        jr nz,.pail
        ld (ix+FFUSE),SHORTF
        ret
.pail:  dec a
        jr nz,.bag
        ld (ix+FPAIL),1
        ret
.bag:   ld (ix+FBAG),12
        ret

; La case qu'il occupe -> A.
WHERE:  ld a,(ix+FT)
        bit 7,(ix+FP)
        ret z
        add a,(ix+FD)
        ret

; Pose un marron. Retenue s'il n'a pas pu.
LAY:    ld a,(ix+FOUT)
        cp (ix+FMAX)
        ccf
        ret c
        call WHERE
        ld l,a
        ld h,MAP/256
        ld a,(hl)
        cp ITEM
        ccf
        ret c
        call SPARESLOT
        ret c
        ld (iy+ST),l
        ld a,(ix+FFUSE)
        ld (iy+SN),a
        push hl                 ; qui ?
        push ix
        pop hl
        ld de,-FIGHT
        add hl,de
        ld a,l
        ld b,0
.who:   sub FSIZE
        jr c,.got
        inc b
        jr .who
.got:   ld (iy+SO),b
        pop hl
        ld a,(ix+FPOW)
        ld (iy+SP),a
        ld (iy+SK),0
        inc (ix+FOUT)
        ld (hl),SHELL
        call PAINT
        ld hl,XLAY
        ld a,3
        call SAY
        or a
        ret

; Une place libre -> IY, sinon retenue. Garde HL.
SPARESLOT: ld iy,SLOT
        ld de,SSIZE
        ld b,SLOTN
.l:     ld a,(iy+ST)
        or a
        ret z
        add iy,de
        djnz .l
        scf
        ret

; ======================================================================
; LES MARRONS, LE FEU
; ======================================================================
SHELLS: ld iy,SLOT
        ld b,SLOTN
.l:     ld a,(iy+ST)
        or a
        jr z,.next
        ld a,(iy+SN)
        or a
        jr z,.next
        push bc
        dec a
        ld (iy+SN),a
        push af
        call z,EXPLODE
        pop af
        call nz,FIZZ
        pop bc
.next:  ld de,SSIZE
        add iy,de
        ld a,b
        and 3
        jr nz,.quiet
        TICK
.quiet: djnz .l
        ret

; La meche raccourcit et gresille. A images restantes.
FIZZ:   ld c,a
        ld a,(FRAME)
        add a,b
        and 3
        ret nz
        ld a,(FRAME)
        rra
        rra
        and 1
        ld b,a
        ld a,(iy+SK)
        or a
        jr z,.shell
        dec a
        ret z                   ; un baril ne change pas
        ld a,TARGET
        add a,b
        jr .put
.shell: ld a,c
        cp 46
        ld a,FUSES
        jr nc,.len
        ld a,c
        cp 20
        ld a,FUSES+2
        jr nc,.len
        ld a,FUSES+4
.len:   add a,b
.put:   ld l,(iy+ST)
        jp PAINTA

; Eclat en croix, depuis la place IY.
EXPLODE: ld a,(iy+SO)
        ld c,a
        rlca
        rlca
        rlca
        rlca
        or BURN
        ld (FLAME),a
        ld a,(iy+SK)
        or a
        jr nz,.free
        ld a,c                  ; il peut en poser un autre
        ld hl,FIGHT+FOUT
        ld de,FSIZE
        or a
.who:   jr z,.back
        add hl,de
        dec a
        jr .who
.back:  dec (hl)
.free:  ld l,(iy+ST)
        ld (iy+ST),0
        ld h,MAP/256
        ld a,(iy+SK)
        cp 2
        jr z,.sky
        ld (hl),FLOOR
.sky:   ld a,l
        push af
        call LICK
        pop af
        ld c,-16
        call .ray
        ld c,16
        call .ray
        ld c,-1
        call .ray
        ld c,1
        call .ray
        ld hl,XBOOM
        ld a,7
        jp SAY
.ray:   push af
        ld b,(iy+SP)
.step:  add a,c
        push af
        push bc
        ld l,a
        call LICK
        pop bc
        jr nz,.stop
        pop af
        djnz .step
        pop af
        ret
.stop:  pop af
        pop af
        ret

; Le feu touche la case L. Z s'il va plus loin.
LICK:
        TICK
        ld a,1
        ld (HOTN),a
        ld h,DANG/256           ; un rival y pense peut-etre en ce moment
        ld (hl),a
        ld h,MAP/256
        ld a,(hl)
        cp BLOCK
        jr z,.stop
        jr nc,.hard
        ld (hl),FIRE
        call PAINT
        ld h,FIRES/256
        ld a,(FLAME)
        ld (hl),a
        xor a
        ret
.hard:  cp CRATE
        jr nz,.chain
        ld (hl),BURNT
        call PAINT
        ld h,FIRES/256
        ld a,(FLAME)
        ld (hl),a
        cp 16
        ld bc,10H
        call c,POINTS
        jr .stop
.chain: cp BURNT
        jr z,.stop
        push iy                 ; marron ou baril : il part a son tour
        ld iy,SLOT
        ld de,SSIZE
        ld b,SLOTN
.l:     ld a,(iy+ST)
        cp l
        jr nz,.n
        ld a,(iy+SK)
        cp 2
        jr z,.n
        ld a,(iy+SN)
        dec a                   ; 0, au repos : devient 255
        cp 3
        jr c,.n
        ld (iy+SN),3
        ld a,(iy+SK)
        or a
        jr z,.n
        ld a,(FLAME)            ; un baril est a qui l'allume
        rrca
        rrca
        rrca
        rrca
        and 15
        ld (iy+SO),a
.n:     add iy,de
        djnz .l
        pop iy
        TICK
.stop:  or 1
        ret

; BC points, si c'est une partie a un joueur.
POINTS: ld a,(DUEL)
        ld hl,DEMO
        or (hl)
        ret nz
        jp SCOREUP

; Les flammes durent, prennent la poudre voisine, s'eteignent.
BURNING: ld hl,HOTN             ; LICK et HOT le disent
        ld a,(hl)
        or a
        ret z
        ld (hl),0
        ld hl,FIRES+10H
        ld b,14
.l:     push bc
        TICK
        REPT 8
        ld a,(hl)
        or a
        call nz,HOT
        inc l
        ENDR
        pop bc
        djnz .l
        ret
HOT:    ld (HOTN),a
        dec a
        ld (hl),a
        ld c,a
        and 15
        jr z,.out
        push hl
        cp BURN-3
        jr z,.spread
        and 3
        jr nz,.done
        ld h,MAP/256
        ld a,c
        rrca
        rrca
        and 1
        add a,(hl)              ; FIRE et BURNT ont deux dessins
        call PAINTA
.done:  pop hl
        ret
.spread: ld a,c
        and 0F0H
        or BURN
        ld (FLAME),a
        ld h,MAP/256
        ld a,(hl)
        cp FIRE
        jr nz,.done             ; une caisse garde sa flamme
        ld a,l
        sub 16
        ld l,a
        call .take
        add a,32
        ld l,a
        call .take
        sub 17
        ld l,a
        call .take
        add a,2
        ld l,a
        call .take
        jr .done
.take:  ld a,(hl)
        cp POWDER
        ld a,l
        ret nz
        push af
        call LICK
        ld h,MAP/256
        pop af
        ret
.out:   ld (hl),a
        push hl
        TICK
        ld h,MAP/256
        ld a,(hl)
        cp BURNT
        ld a,FLOOR
        jr nz,.floor
        call RND                ; que cachait la caisse ?
        cp 104
        ld a,FLOOR
        jr nc,.floor
        call RND
        and 15
        push hl
        ld hl,CHANCE
        add a,l
        ld l,a
        jr nc,.nc
        inc h
.nc:    ld a,(hl)
        pop hl
.floor: ld (hl),a
        call PAINT
        pop hl
        ret
CHANCE: DB ITEM,ITEM,ITEM,ITEM,ITEM+1,ITEM+1,ITEM+1,ITEM+1
        DB ITEM+2,ITEM+2,ITEM+2,ITEM+3,ITEM+3,ITEM+4,ITEM+5,ITEM+5

; Qui est dans le feu ?
TOUCH:  ld ix,FIGHT
        ld b,4
.l:     push bc
        ld a,(ix+FON)
        dec a
        jr nz,.next
        call WHERE
        ld l,a
        ld h,MAP/256
        ld a,(hl)
        cp FIRE
        jr nz,.next
        ld a,(ix+FINV)
        or a
        jr nz,.next
        ld a,(ix+FPAIL)
        or a
        jr z,.dead
        ld (ix+FPAIL),0         ; le seau d'eau a servi
        ld (ix+FINV),40
        ld hl,XPAIL
        ld a,8
        call SAY
        ld a,b
        cp 4
        call z,HUDKIT
        jr .next
.dead:  ld (ix+FON),2
        ld (ix+FSTEP),40
        ld h,FIRES/256
        ld a,(hl)
        and 0F0H
        jr nz,.cry              ; pas le feu du joueur
        ld a,b
        cp 4
        jr z,.cry               ; le sien
        ld bc,500H
        call POINTS
.cry:   ld hl,XDEATH
        ld a,9
        call SAY
        call COUNTUP
.next:
        TICK
        ld de,FSIZE
        add ix,de
        pop bc
        djnz .l
        ret

; Combien sont debout ? A la fin, un sursis : les flammes jugent encore.
COUNTUP: ld hl,FIGHT+FON
        ld de,FSIZE
        ld bc,400H
.l:     ld a,(hl)
        dec a
        jr nz,.n
        inc c
.n:     add hl,de
        djnz .l
        ld a,c
        ld (ALIVE),a
        TICK
        push ix
        call HUDRIVAL
        pop ix
        ld a,(ENDT)
        or a
        ret nz
        ld a,(ALIVE)
        cp 2
        jr c,.end
        ld a,(DEMO)
        or a
        ret nz
        ld a,(FIGHT+FON)        ; les joueurs sont-ils tous a terre ?
        dec a
        ret z
        ld a,(DUEL)
        or a
        jr z,.end
        ld a,(FIGHT+FSIZE+FON)
        dec a
        ret z
.end:   ld a,45
        ld (ENDT),a
        ret

; Le temps, puis le bouquet final.
TIMERS: ld hl,ENDT
        ld a,(hl)
        cp 2
        jr c,.clock
        dec (hl)
        ret
.clock: ld hl,TIMEC
        dec (hl)
        ret nz
        ld a,(TIME)
        or a
        jr z,.sky
        ld (hl),27
        dec a
        ld (TIME),a
        push af
        call HUDTIME
        pop af
        ret nz
        ld de,TSKY
        ld hl,BUF+15*64+39
        call PUTSW
        ld hl,XALARM
        ld a,8
        jp SAY
.sky:   ld a,(RATE)             ; de plus en plus de fusees
        ld (hl),a
        cp 7
        jr c,.fast
        dec a
        ld (RATE),a
.fast:  ld c,8
.find:  call RND
        and 7FH
        ld l,a
        and 15
        jr z,.other
        ld a,l
        cp 11H
        jr c,.other
        ld h,MAP/256
        ld a,(hl)
        cp FIRE
        jr c,.here
.other: dec c
        jr nz,.find
        ret
.here:  call SPARESLOT
        ret c
        ld (iy+ST),l
        ld (iy+SN),30
        ld (iy+SO),4
        ld (iy+SP),1
        ld (iy+SK),2
        ld hl,XFALL
        ld a,4
        jp SAY


; ======================================================================
; LA REFLEXION DES RIVAUX
; ======================================================================
; Un rival a la fois, par etapes courtes, tant qu'il reste du temps :
;   0 choisir le rival, 1 effacer DANG, 2 y porter les eclats a venir, 3 la
;   poudre qui les prolonge, 4 et 5 chercher de case en case, puis decider.
; Avant de poser, il refait 3 a 5 comme si le marron etait la (TMODE a 1) : pas
; d'abri a temps, pas de marron.
THINK:  exx
        ld a,b
        exx
        cp 18                   ; de quoi finir la plus longue etape
        ret c
        cp 200
        ret nc
        ld hl,THINK
        push hl
        TICK
        ld ix,(TIX)
        ld a,(TSTATE)
        or a
        jr z,TPICK
        dec a
        jp z,TCLEAR
        dec a
        jp z,TRAYS
        dec a
        jp z,TTRAIL
        dec a
        jp z,TSTART
        jp TFIND

TPICK:  ld de,FSIZE
        add ix,de
        push ix
        pop hl
        ld a,l
        cp FIGHTE&255
        jr nz,.ok
        ld hl,FIGHT
.ok:    ld (TIX),hl
        push hl
        pop ix
        ld a,(ix+FON)
        dec a
        ret nz
        ld a,(ix+FAI)
        or a
        ret z
        ld a,(ix+FT)
        add a,(ix+FD)
        ld (TS),a
        cp (ix+FPT)
        jr nz,.think
        ld a,(ix+FPW)           ; en route, et la suite est deja decidee
        or a
        jr z,.think
        ld a,(ix+FD)
        or a
        ret nz
.think: call RND                ; les moins doues ont des absences
        cp (ix+FSKILL)
        ret nc
        xor a
        ld (TMODE),a
        ld iy,SLOT              ; les echeances, en huit images
        ld de,SSIZE
        ld bc,SLOTN*256
.l:     ld a,(iy+ST)
        or a
        jr z,.idle
        ld a,(iy+SN)
        or a
        jr z,.idle
        inc c
        rrca
        rrca
        rrca
        and 31
        inc a
        or 80H
        jr .put
.idle:  ld a,7FH
.put:   ld (iy+SE),a
        add iy,de
        ld a,b
        and 3
        jr nz,.quiet
        TICK
.quiet: djnz .l
        ld a,(HOTN)
        or c
        ld (DANY),a
        ld a,1
        ld (TSTATE),a
        ret

; DANG : 0 partout, 1 la ou il y a deja des flammes.
TCLEAR: ld a,2
        ld (TSTATE),a
        ld a,(HOTN)
        or a
        ld hl,DANG+10H
        jr nz,.fire
        call WIPE
        ld a,(DANY)
        or a
        ret nz
        ld a,4
        ld (TSTATE),a
        ret
.fire:  ld b,14
.l:
        TICK
        REPT 8
        ld h,FIRES/256
        ld a,(hl)
        add a,255               ; retenue si la case brule
        sbc a,a
        and 1
        ld h,DANG/256
        ld (hl),a
        inc l
        ENDR
        djnz .l
        ret

; Met a zero les 112 cases de la page HL.
WIPE:   ld d,h
        ld e,l
        inc e
        ld (hl),0
        ld a,7
.l:     ld bc,16
        ldir
        push af
        TICK
        pop af
        dec a
        jr nz,.l
        ret

; Un marron ou une fusee par etape. Ceux qu'il allume reviennent plus tard.
TRAYS:  ld iy,SLOT
        ld de,SSIZE
        ld b,SLOTN
.l:     bit 7,(iy+SE)
        jr nz,.one
        add iy,de
        ld a,b
        and 7
        jr nz,.quiet
        TICK
.quiet: djnz .l
        ld a,3
        ld (TSTATE),a
        xor a
        ld (TROW),a
        ld a,(POWN)
        or a
        ret nz
        ld a,4
        ld (TSTATE),a
        ret
.one:   res 7,(iy+SE)
        TICK
        ld d,(iy+SE)
        ld a,(iy+ST)
        or a
        ret z                   ; il vient d'eclater
        ld e,a
        ld a,(iy+SP)
        ld (RNG),a

; Un eclat depuis la case E, a l'echeance D, de portee RNG.
RAYS:   ld l,e
        ld h,DANG/256
        call .mark
        ld c,-16
        call .ray
        ld c,16
        call .ray
        TICK
        ld c,-1
        call .ray
        ld c,1
.ray:   ld a,(RNG)
        ld b,a
        ld l,e
.s:     ld a,l
        add a,c
        ld l,a
        ld h,MAP/256
        ld a,(hl)
        cp BLOCK
        jr nc,.hard
        ld h,DANG/256
        call .mark
        djnz .s
        ret
.mark:  ld a,(hl)
        or a
        jr z,.set
        cp d
        ret c
.set:   ld (hl),d
        ret
.hard:  cp KEG                  ; un marron ou un baril partira aussi
        ret c
        cp SHELL+1
        ret nc
        TICK
        ld a,l
        push bc
        push de
        ld c,d
        ld hl,SLOT
        ld de,SSIZE
        ld b,SLOTN
.find:  cp (hl)
        jr z,.got
        add hl,de
        djnz .find
        jr .no
.got:   ld de,SE
        add hl,de
        ld a,(hl)
        and 7FH
        cp c
        jr c,.no
        jr z,.no
        ld a,c
        or 80H
        ld (hl),a
.no:    pop de
        pop bc
        ret

; La poudre voisine d'un danger en devient un. Une rangee par etape : sept en
; descendant, sept en remontant.
TTRAIL: ld hl,TROW
        ld a,(hl)
        inc (hl)
        cp 14
        jr c,.row
        ld a,4
        ld (TSTATE),a
        ret
.row:   ld c,1
        cp 7
        jr c,.down
        ld b,a
        ld a,13
        sub b
        ld c,-1
.down:  inc a
        rlca
        rlca
        rlca
        rlca
        bit 7,c
        jr z,.left
        add a,14
.left:  inc a
        ld l,a
        TICK
        ld b,15
.l:     ld h,MAP/256
        ld a,(hl)
        dec a
        jr z,.powder
.next:  ld a,l
        add a,c
        ld l,a
        djnz .l
        ret
.powder:
        TICK
        ld h,DANG/256
        ld a,(hl)
        or a
        jr nz,.next
        ld e,l
        ld a,l
        sub 16
        ld l,a
        ld a,(hl)
        or a
        jr nz,.take
        ld a,l
        add a,32
        ld l,a
        ld a,(hl)
        or a
        jr nz,.take
        ld a,l
        sub 17
        ld l,a
        ld a,(hl)
        or a
        jr nz,.take
        inc l
        inc l
        ld a,(hl)
.take:  ld l,e
        ld (hl),a
        TICK
        jr .next

; La recherche part de TS.
TSTART: ld a,5
        ld (TSTATE),a
        ld hl,VISIT+10H
        call WIPE
        ld a,(TS)
        ld (QUEUE),a
        ld l,a
        ld h,VISIT/256
        ld (hl),80H
        ld h,DANG/256
        ld a,(hl)
        ld (ESC),a              ; en danger : seul compte l'abri
        ld a,QUEUE&255
        ld (QHEAD),a
        inc a
        ld (QTAIL),a
        xor a
        ld (BESTV),a
        ld a,(ix+FOUT)
        cp (ix+FMAX)
        sbc a,a
        ld (READY),a            ; non nul : il a un marron en main
        ld hl,FIGHT             ; l'adversaire le plus proche
        ld bc,4FFH
.l:     push hl
        ld a,(TIX)
        cp l
        jr z,.n
        ld a,(hl)
        dec a
        jr nz,.n
        inc hl
        ld a,(hl)
        ld (TGT),a
        ld a,(TS)
        call APART
        cp c
        jr nc,.n
        ld c,a
        ld a,(TGT)
        ld (TGTB),a
.n:     pop hl
        ld de,FSIZE
        add hl,de
        TICK
        djnz .l
        ld a,(TGTB)
        ld (TGT),a
        ret

; Cases entre A et TGT, sans les blocs -> A. Garde BC et HL.
APART:  ld d,a
        ld a,(TGT)
        ld e,a
        and 15
        ld (APARTC),a
        ld a,d
        and 15
        push hl
        ld hl,APARTC
        sub (hl)
        jr nc,.c
        neg
.c:     ld (hl),a
        ld a,d
        rrca
        rrca
        rrca
        rrca
        and 7
        ld d,a
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and 7
        sub d
        jr nc,.r
        neg
.r:     add a,(hl)
        pop hl
        ret

; Une case de la file : ses voisines, puis ce qu'elle vaut.
TFIND:  ld hl,(QHEAD)           ; L tete, H queue
        ld a,l
        cp h
        jp z,DECIDE
        inc a
        ld (QHEAD),a
        ld h,QUEUE/256
        ld e,(hl)               ; E la case
        ld d,VISIT/256
        ld a,(de)
        ld c,a                  ; C direction et distance
        ld b,0                  ; B caisses voisines
        and 31
        cp DMAX
        jr nc,.eval
        inc a
        ld d,a
        rrca
        rrca
        and 7
        add a,d
        ld (WHEN),a             ; l'heure d'arrivee a cote
        ld a,c
        cp 80H
        jr z,.first
        inc a
        ld (CODE),a
        ld a,e
        sub 16
        call .look
        TICK
        ld a,e
        add a,16
        call .look
        TICK
        ld a,e
        dec a
        call .look
        ld a,e
        inc a
        call .look
        jr .eval
.first: ld a,1
        ld (CODE),a
        ld a,e
        sub 16
        call .look
        ld a,21H
        ld (CODE),a
        ld a,e
        add a,16
        call .look
        TICK
        ld a,41H
        ld (CODE),a
        ld a,e
        dec a
        call .look
        ld a,61H
        ld (CODE),a
        ld a,e
        inc a
        call .look
.eval:
        TICK
        ld d,DANG/256
        ld a,(de)
        or a
        ret nz                  ; on ne s'arrete pas dans un danger
        ld a,(ESC)
        or a
        jr z,.worth
        ld a,1                  ; le premier abri est le bon
        ld (BESTV),a
        ld a,c
        ld (BESTC),a
        jp DECIDE
.worth: ld a,(ix+FNOGO)
        cp e
        ret z
        push de
        push bc
        ld a,e
        call APART
        ld h,a                  ; H : distance de l'adversaire
        pop bc
        pop de
        TICK
        ld l,0                  ; L : 1 s'il faut poser ici
        ld a,(READY)
        or a
        ld a,60
        jr z,.empty
        inc b
        dec b
        jr z,.foe
        ld l,1
.crate: add a,8                 ; 8 par caisse voisine
        djnz .crate
.foe:   ld b,a
        ld a,h
        cp 3
        ld a,b
        jr nc,.empty
        add a,16                ; un adversaire a portee
        ld l,1
.empty: add a,60                ; mieux vaut s'approcher : 3 par case, et
        sub h                   ; marcher coute 2
        sub h
        sub h
        ld b,a
        ld d,MAP/256
        ld a,(de)
        sub ITEM
        cp 6
        ld a,b
        jr nc,.plain
        add a,26
.plain: ld b,a
        ld a,c
        and 31
        ld d,a
        ld a,b
        sub d
        sub d
        ld b,a
        ld a,(BESTV)
        cp b
        ret nc
        ld a,b
        ld (BESTV),a
        ld a,c
        ld (BESTC),a
        ld a,l
        ld (BESTW),a
        ret
; Voisine A : la noter si elle est libre et sans feu a l'arrivee.
.look:  ld l,a
        ld h,MAP/256
        ld a,(hl)
        cp BLOCK
        jr nc,.solid
        ld h,VISIT/256
        ld a,(hl)
        or a
        ret nz
        ld h,DANG/256
        ld a,(hl)
        or a
        jr z,.free
        ld d,a
        ld a,(WHEN)
        sub d
        inc a
        cp 4
        ret c
.free:  ld a,(CODE)
        ld h,VISIT/256
        ld (hl),a
        ld d,l
        ld hl,QTAIL
        ld a,(hl)
        inc (hl)
        ld l,a
        ld h,QUEUE/256
        ld (hl),d
        ret
.solid: cp CRATE
        ret nz
        inc b
        ret

DECIDE: xor a
        ld (TSTATE),a
        ld a,(TS)
        ld (ix+FPT),a
        ld (ix+FPW),0
        ld a,(TMODE)
        or a
        jr nz,.check
        ld a,(BESTV)
        or a
        ret z
        ld a,(BESTC)
        cp 80H
        jr z,.here
        ld (ix+FNOGO),0
.go:    ld a,(BESTC)            ; direction 0 a 3 -> bit 3 a 6
        rlca
        rlca
        rlca
        and 3
        ld b,a
        ld a,8
        jr z,.set
.sh:    add a,a
        djnz .sh
.set:   ld (ix+FPW),a
        ret
.here:  ld a,(ESC)
        or a
        ret nz
        ld a,(BESTW)
        or a
        ret z
        call .still
        ret nz
        ld a,1                  ; et si je posais ?
        ld (TMODE),a
        ld a,3
        ld (TSTATE),a
        xor a
        ld (TROW),a
        ld a,(ix+FPOW)
        ld (RNG),a
        ld a,(ix+FFUSE)
        rrca
        rrca
        rrca
        and 31
        inc a
        ld d,a
        ld a,(TS)
        ld e,a
        jp RAYS
.check: ld a,(BESTV)
        or a
        jr z,.never
        call .still
        ret nz
        call LAY
        jr nc,.go
        ret
.never: ld a,(TS)
        ld (ix+FNOGO),a
        ret
.still: ld a,(TS)               ; Z s'il est arrete sur TS
        cp (ix+FT)
        ret nz
        ld a,(ix+FD)
        or a
        ret

; ======================================================================
; AFFICHAGE
; ======================================================================
SHOW:   ld hl,UNDO
        ld (UPTR),hl
        call SPRITES
        call BLIT
        jp ERASE

SPRITES: ld ix,FIGHT
        ld b,4
.l:     push bc
        ld a,(ix+FON)
        or a
        jr z,.next
        dec a
        jr nz,.hurt
        ld a,(ix+FINV)
        and 2
        call z,STAND
        jr .next
.hurt:  ld a,(ix+FSTEP)         ; il roussit, puis file en fumee
        ld hl,IBURN
        cp 24
        jr c,.smoke
        and 4
        jr z,.put
        ld hl,IBURN2
        jr .put
.smoke: ld hl,ISMOKE
        and 8
        jr z,.put
        ld hl,ISMOKE2
.put:
        TICK
        call PLACE
        ld a,(ix+FFACE)
        call DRAW
.next:  ld de,FSIZE
        add ix,de
        pop bc
        djnz .l
        ret

; L'artificier IX, d'apres sa pose deja prete. B : 4 pour le premier.
STAND:  ld a,4
        sub b
        add a,a
        bit 2,(ix+FSTEP)
        jr z,.one
        inc a
.one:   add a,a
        add a,(ix+FFACE)
        add a,a
        ld h,a
        TICK
        call PLACE
        ld a,b                  ; pair ou impair
        and 1
        add a,h
        ld e,a
        add a,a
        add a,e
        ld e,a
        ld a,c                  ; ligne du haut
        sub 5
        ld l,a
        ld h,DIV3/256
        ld d,(hl)
        ld a,d
        and 3
        add a,e
        ld l,a                  ; numero de la pose, x 32
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld a,h
        cp 8
        ld a,BODIES/256
        jr c,.first
        ld a,BODIES2/256-8
.first: add a,h
        ld h,a
        push hl
        ld a,d
        and 3CH                 ; rangee x 4, soit l'adresse / 16
        rlca
        rlca
        rlca
        rlca
        ld h,a
        and 0C0H
        srl b
        or b
        ld l,a
        ld a,h
        and 3
        add a,BUF/256
        ld h,a
        call KEEP
        pop de
        ld b,3
.row:
        REPT 5
        ld a,(de)
        and (hl)
        inc e
        ld c,a
        ld a,(de)
        or c
        inc e
        ld (hl),a
        inc l
        ENDR
        TICK
        ld a,l
        add a,59
        ld l,a
        jr nc,.nc
        inc h
.nc:    djnz .row
        ret

; Place de l'artificier IX : X en B, ligne des pieds en C. Garde HL.
PLACE:  ld a,(ix+FT)
        and 15
        add a,a
        add a,a
        add a,a
        sub 4
        ld b,a
        ld a,(ix+FT)
        rrca
        rrca
        rrca
        rrca
        and 7
        ld c,a
        add a,a
        add a,c
        add a,a
        add a,2
        ld c,a
        ld a,(ix+FP)
        rlca
        rlca
        rlca
        and 7
        ld e,a                  ; huitiemes de case
        ld a,(ix+FD)
        inc a
        jr z,.west
        dec a
        ret z
        dec a
        jr z,.east
        ld d,a                  ; 15 vers le bas, -17 vers le haut
        ld a,e
        cp 3
        jr c,.v
        dec a
        cp 6
        jr c,.v
        dec a
.v:     bit 7,d
        jr z,.south
        neg
.south: add a,c
        ld c,a
        ret
.west:  ld a,b
        sub e
        ld b,a
        ret
.east:  ld a,b
        add a,e
        ld b,a
        ret

; Dessine la case L (HL dans MAP) d'apres son octet. Garde tout.
PAINT:  ld a,(hl)
; Dessin A dans la case L.
PAINTA: push hl
        push de
        push bc
        ld e,l
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld bc,TILES
        add hl,bc
        ld a,e                  ; BUF + 128 x rangee + 4 x colonne - 66
        and 15
        add a,a
        add a,a
        ld c,a
        ld a,e
        rlca
        rlca
        rlca
        rlca
        and 7
        rra
        ld d,a
        ld a,0
        rra
        add a,c
        add a,TILE0&255
        ld e,a
        ld a,d
        adc a,TILE0//256
        ld d,a
        TICK
        ldi
        ldi
        ldi
        ldi
        ld a,e
        add a,60
        ld e,a
        jr nc,.nc
        inc d
.nc:    ldi
        ldi
        ldi
        ldi
        pop bc
        pop de
        pop hl
        ret

; Garde ce qu'il y a en HL : trois rangees de cinq caracteres, l'adresse.
KEEP:   push hl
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
        pop hl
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
.line:  push bc
        call KEEP
        pop bc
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
HUDLIVES: ld a,(DUEL)
        or a
        ret nz
        ld a,(LIVES)
        add a,'0'
        ld (VIDEO+33),a
        ret

; En haut le score, ou les manches gagnees ; en bas le materiel.
HUD:    ld a,(DUEL)
        or a
        jr nz,.duel
        ld ix,PANELS
        call WORDS
        ld hl,VIDEO+6
        ld de,SCORE+2
        call PUT6
        ld hl,VIDEO+20
        ld de,BEST+2
        call PUT6
        call HUDLIVES
        ld hl,VIDEO+62
        call STAGENO
        call HUDKIT
        jr .both
.duel:  ld ix,PANELD
        call WORDS
        ld hl,WINS
        ld a,(hl)
        add a,'0'
        ld (VIDEO+10),a
        inc hl
        ld a,(hl)
        add a,'0'
        ld (VIDEO+24),a
        ld a,(DUEL)
        cp 3
        jr nz,.both
        ld hl,VIDEO+28
        ld de,TRIVAL
        call PUTSW
        ld a,(WINS+2)
        add a,'0'
        ld (VIDEO+36),a
.both:  call HUDRIVAL
HUDTIME: ld hl,VIDEO+46
        ld a,(TIME)
        jp PUT2

; Numero de la place, tours compris.
STAGENO: ld a,(ROUND)
        add a,a
        add a,a
        add a,a
        ld b,a
        ld a,(STAGE)
        add a,b
        jp PUT2

; Materiel du joueur seul, dans BUF.
HUDKIT: ld a,(DUEL)
        ld hl,DEMO
        or (hl)
        ret nz
        push ix
        ld ix,KITW
        call WORDS
        ld ix,FIGHT
        ld a,(ix+FMAX)
        add a,'0'
        ld (BUF+15*64+8),a
        ld a,(ix+FPOW)
        add a,'0'
        ld (BUF+15*64+18),a
        ld a,(ix+FFUSE)
        cp LONGF
        ld hl,BUF+15*64+21
        ld de,TSHORT
        call nz,PUTSW
        ld a,(ix+FPAIL)
        or a
        ld hl,BUF+15*64+34
        ld de,TPAIL
        call nz,PUTSW
        pop ix
        ret

; Combien de rivaux encore debout, a droite.
HUDRIVAL: ld a,(DUEL)
        cp 2
        ret z
        ld hl,BUF+15*64+54
        ld de,TRIVAL
        call PUTSW
        ld b,3
        ld hl,FIGHT+FSIZE+FON
        ld a,(DUEL)
        or a
        jr z,.count
        ld b,2
        ld hl,FIGHT+2*FSIZE+FON
.count: ld de,FSIZE
        ld c,'0'
.l:     ld a,(hl)
        dec a
        jr nz,.n
        inc c
.n:     add hl,de
        djnz .l
        ld a,c
        ld (BUF+15*64+61),a
        ret

; ======================================================================
; UNE PLACE
; ======================================================================
BUILD:  ld hl,ZEROS
        ld de,ZEROS+1
        ld bc,ZEROE-ZEROS-1
        ld (hl),0
        ldir
        ld hl,FIRES
        ld de,FIRES+1
        ld bc,255
        ld (hl),0
        ldir
        ld hl,MAP
        ld de,MAP+1
        ld bc,143
        ld (hl),BLOCK
        ldir
        ld hl,BUF
        call CLEAR
        ld hl,BUF+65            ; les maisons, des deux cotes
        ld de,61
        ld b,14
.side:  ld (hl),0AAH
        add hl,de
        ld (hl),95H
        inc hl
        inc hl
        inc hl
        djnz .side
        call STAGEAT            ; le plan : un quart, les autres en miroir
        ld iy,SLOT
        ld hl,MAP+11H
.cell:  push hl
        ld a,l
        and 15
        cp 9
        jr c,.west
        ld b,a
        ld a,16
        sub b
.west:  dec a
        ld c,a
        ld a,l
        and 70H
        cp 50H
        jr c,.north
        ld b,a
        ld a,80H
        sub b
.north: sub 10H
        rrca
        or c
        ld l,a
        ld h,0
        add hl,de
        ld a,(hl)
        pop hl
        ld b,BLOCK
        cp '#'
        jr z,.put
        ld b,KEG
        cp 'K'
        jr z,.keg
        ld b,POWDER
        cp ':'
        jr z,.trail
        ld b,FLOOR
        cp '?'
        jr nz,.put
        call RND                ; des caisses au hasard
        cp 200
        jr nc,.put
        ld b,CRATE
        jr .put
.trail: ld a,1
        ld (POWN),a
        jr .put
.keg:   ld (iy+ST),l
        ld (iy+SO),4
        ld (iy+SP),2
        ld (iy+SK),1
        ld a,b
        ld bc,SSIZE
        add iy,bc
        ld b,a
.put:   ld (hl),b
        call PAINT
        inc l
        ld a,l
        and 15
        jr nz,.more
        inc l
.more:  ld a,l
        cp 80H
        jr c,.cell

        ld a,90                 ; secondes avant le bouquet
        ld (TIME),a
        ld a,27
        ld (TIMEC),a
        ld a,24
        ld (RATE),a
        ld hl,FIGHT
        ld (TIX),hl
        call STAGEAT            ; les rivaux, d'apres la place
        ld hl,32
        add hl,de
        ld a,(DEMO)
        or a
        ld a,3
        jr nz,.many
        ld a,(DUEL)
        or a
        ld a,(hl)
        jr z,.many
        ld a,(DUEL)             ; 2 : un adversaire ; 3 : trois
        cp 3
        jr z,.many
        ld a,1
.many:  ld c,a
        inc hl
        ld de,FOE
        push bc
        ld bc,4
        ldir
        pop bc
        inc c
        ld ix,FIGHT             ; ils entrent en lice
        ld hl,PLACES
        ld b,c
.f:     push bc
        ld (ix+FON),1
        ld a,(hl)
        ld (ix+FT),a
        inc hl
        ld (ix+FINV),50
        ld (ix+FFUSE),LONGF
        ld a,(FOE)              ; marrons, portee, vitesse, talent
        ld (ix+FMAX),a
        ld a,(FOE+1)
        ld (ix+FPOW),a
        ld a,(ROUND)            ; plus vifs aux tours suivants
        or a
        ld b,0
        ld a,(FOE+3)
        jr z,.skill
        ld b,6
        ld a,250
.skill: ld (ix+FSKILL),a
        ld a,(FOE+2)
        add a,b
        ld (ix+FV),a
        ld (ix+FAI),1
        ld de,FSIZE
        add ix,de
        pop bc
        djnz .f
        ld ix,FIGHT
        ld a,(DEMO)
        or a
        jr nz,.demo
        ld de,KIT
        call .human
        ld a,(DUEL)
        or a
        ret z
        ld ix,FIGHT+FSIZE
        ld de,KIT0
        call .human
        ld ix,FIGHT
        ld de,KIT0
.human: ld (ix+FAI),0
        push ix
        pop hl
        ld bc,FMAX
        add hl,bc
        ex de,hl
        ld bc,5
        ldir
        ld a,(hl)
        ld (ix+FV),a
        ld (ix+FOUT),0
        ret
.demo:  ld b,4                  ; en demonstration, tous se valent
.d:     ld (ix+FMAX),2
        ld (ix+FPOW),2
        ld (ix+FV),32
        ld (ix+FSKILL),240
        ld de,FSIZE
        add ix,de
        djnz .d
        ret
PLACES: DB 71H,1FH,11H,7FH

; La description de la place -> DE.
STAGEAT: ld a,(STAGE)
        dec a
        add a,a
        ld l,a
        ld h,0
        ld de,STAGETAB
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ret

; ======================================================================
; PAGES
; ======================================================================
; Avant la manche : le numero, le nom, un conseil.
CARD:   call SCREEN
        ld a,(DUEL)
        or a
        jr nz,.duel
        ld hl,VIDEO+5*64+27
        ld de,TPLACE
        call PUTSW
        inc hl
        call STAGENO
        jr .name
.duel:  ld ix,CARDD
        call WORDS
        ld a,(WINS)
        add a,'0'
        ld (VIDEO+5*64+27),a
        ld a,(WINS+1)
        add a,'0'
        ld (VIDEO+5*64+38),a
.name:  call STAGEAT
        ld hl,37
        add hl,de
        ex de,hl
        ld b,8
        call CENTRE
        ld a,(DUEL)
        or a
        ld b,10
        call z,CENTRE
        ld hl,JCARD
        call PLAYALL
        ld hl,VIDEO             ; le feu court le long d'une trainee de
        ld de,BUF               ; poudre : le temps de lire
        ld bc,1024
        ldir
        ld l,61H
.powder: ld a,POWDER
        call PAINTA
        inc l
        ld a,l
        cp 70H
        jr nz,.powder
        ld l,60H
.fire:  push hl
        ld a,l                  ; derriere, plus rien
        cp 62H
        jr c,.first
        dec l
        dec l
        xor a
        call PAINTA
        inc l
        inc l
.first: ld a,l
        and 15
        jr z,.none
        and 1
        add a,FIRE
        call PAINTA
.none:  call BLIT
        ld a,3
        call FREEZE
        pop hl
        ld a,(KEYS)
        and 80H
        ret nz
        inc l
        ld a,l
        cp 70H
        jr nz,.fire
        ret

; Les huit places sont prises : le bouquet est pour lui.
FINALE: ld a,(DEMO)
        or a
        ret nz
        call SCREEN
        ld hl,BUF
        call CLEAR
        ld ix,ENDW
        call WORDS
        ld hl,JEND
        call PLAYALL
        ld hl,FIGHT             ; quatre gerbes a la fois : X, ligne, age
        ld a,2
        ld b,4
.first: ld (hl),40
        inc hl
        ld (hl),20
        inc hl
        ld (hl),a
        inc hl
        add a,3
        djnz .first
        ld b,220
.frame: push bc
        exx
        ld b,TICKS
        exx
        ld hl,UNDO
        ld (UPTR),hl
        ld a,b                  ; il saute de joie
        rra
        rra
        and 3
        add a,34
        ld c,a
        ld b,60
        ld hl,LOOKS
        ld a,1
        call DRAW
        ld hl,FIGHT
        ld b,4
.shot:  push bc
        ld b,(hl)
        inc hl
        ld c,(hl)
        inc hl
        inc (hl)
        ld a,(hl)
        cp 12
        jr c,.on
        ld (hl),0               ; une autre, ailleurs
        dec hl
        call RND
        and 31
        add a,8
        ld (hl),a
        dec hl
        call RND
        and 7FH
        cp 118
        jr c,.x
        sub 40
.x:     ld (hl),a
        inc hl
        inc hl
        push hl
        ld hl,XBOOM
        ld a,7
        call SAY
        pop hl
        jr .next
.on:    push hl
        ld hl,IBOOM
        ld de,8
        cp 3
        jr c,.size
        add hl,de
        cp 7
        jr c,.size
        add hl,de
.size:  ld a,1
        call DRAW
        pop hl
.next:  inc hl
        pop bc
        djnz .shot
        call BLIT
        call ERASE
        call SOUND
        call IDLE
        pop bc
        djnz .frame
        ld a,20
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
        ld hl,41H               ; les six bonus, a leur place
        ld a,ITEM
.icon:  push af
        call PAINTA
        ld a,l
        xor 8
        ld l,a
        and 8
        jr nz,.same
        ld a,l
        add a,16
        ld l,a
.same:  pop af
        inc a
        cp ITEM+6
        jr nz,.icon
SHOWGAME: ld a,(GAME)
        ld hl,TGAMES
        or a
        jr z,.got
        ld de,41
        ld b,a
.l:     add hl,de
        djnz .l
.got:   ex de,hl
        ld hl,BUF+13*64+2
        call PUTSW
        ld de,TONE
        ld a,(GAME)
        cp 2
        jr c,.keys
        ld de,TTWO
.keys:  ld hl,BUF+14*64+2
        jp PUTSW

; Sur la page de titre, les artificiers marchent sur place.
PARADE: ld hl,FRAME
        ld a,(hl)
        add a,4
        ld (hl),a
        ld hl,UNDO
        ld (UPTR),hl
        ld hl,LOOKS
        ld bc,5013H             ; X 80, ligne 19
.l:     push bc
        push hl
        ld a,(FRAME)
        add a,b
        and 4
        jr z,.one
        ld de,7
        add hl,de
.one:   ld a,1
        call DRAW
        pop hl
        ld de,14
        add hl,de
        pop bc
        ld a,b
        add a,12
        ld b,a
        cp 126
        jr c,.l
        call BLIT
        jp ERASE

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

; La musique du jeu : une marche de fete, une note toutes les six images. Pendant
; le bouquet final, un autre air, plus vif.
MUSIC:  ld a,(HUMON)
        or a
        ret z
        ld a,(ENDT)
        or a
        jr nz,QUIET
        ld a,(TIME)
        or a
        ld bc,604H              ; B duree, C son
        jr nz,.calm
        ld bc,403H
.calm:  ld hl,MUSN
        inc (hl)
        ld a,(hl)
        cp b
        jr c,.hold
        ld (hl),0
        ld hl,MUSI
        ld a,(hl)
        inc a
        and 63
        ld (hl),a
.hold:  ld a,(MUSN)
        cp c                    ; les notes sont detachees
        jr nc,QUIET
        ld a,(TIME)
        or a
        ld a,(MUSI)
        ld hl,SONG
        jr nz,.note
        and 15
        ld hl,SKYSONG
.note:  ld e,a
        ld d,0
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
        ORG ($+255)//256*256    ; DIV3 dans une seule page
; Ligne -> rangee x 4 + reste.
DIV3:   DB 0,1,2,4,5,6,8,9,10,12,13,14,16,17,18,20,21,22,24,25,26,28,29,30
        DB 32,33,34,36,37,38,40,41,42,44,45,46,48,49,50,52,53,54,56,57,58,60,61,62

; Les cases, 8 points sur 6, dans l'ordre des numeros de MAP.
TILES:
; Sol.
        SEMI "........","........","........"
        SEMI "........","........","........"
; Poudre.
        SEMI "........","..X..X..","........"
        SEMI ".X..X..X","........","..X..X.."
; Un marron de plus.
        SEMI ".XXXXX..","XXXX.XX.","XX...XX."
        SEMI "XX...XX.",".XXXXX..","........"
; Portee.
        SEMI ".XXXXX..","XXX.XXX.","X.....X."
        SEMI "XXX.XXX.",".XXXXX..","........"
; Chaussures.
        SEMI ".XXXXX..","XX.XXXX.","XX.XXXX."
        SEMI "XX...XX.",".XXXXX..","........"
; Meche courte.
        SEMI ".XXXXX..","XXXX..X.","XX..XXX."
        SEMI "X.XXXXX.",".XXXXX..","........"
; Seau d'eau.
        SEMI ".XXXXX..","X.XXX.X.","X.....X."
        SEMI "XX...XX.",".XXXXX..","........"
; Sac de poudre.
        SEMI ".XXXXX..","XXX.XXX.","XX...XX."
        SEMI "X.....X.",".XXXXX..","........"
; Le feu.
        SEMI "X..X..X.",".XX.XX.X","X.XXXX.."
        SEMI "..XXXX.X","X.XX.XX.",".X..X..X"
        SEMI ".X..X..X","X.XX.XX.","..XXXX.X"
        SEMI "X.XXXX..",".XX.XX.X","X..X..X."
; Un marron, la meche entiere.
        SEMI "......XX",".....X..",".XXXXXX."
        SEMI ".X.XX.X.",".XXXXXX.","........"
        SEMI "......X.",".....X.X",".XXXXXX."
        SEMI ".X.XX.X.",".XXXXXX.","........"
; Plus qu'a moitie.
        SEMI "........",".....XX.",".XXXXXX."
        SEMI ".X....X.",".XXXXXX.","........"
        SEMI "......X.",".....X..",".XXXXXX."
        SEMI ".X.XX.X.",".XXXXXX.","........"
; Presque plus.
        SEMI "....X...","..X..X..",".XXXXXX."
        SEMI ".XXXXXX.",".XXXXXX.","........"
        SEMI "...X..X.","....X...",".XXXXXX."
        SEMI ".X....X.",".XXXXXX.","........"
; Un bloc : une maison.
        SEMI "XXXXXXX.","XXXXXXX.","XXXXXXX."
        SEMI "XXXXXXX.","XXXXXXX.","........"
; Une caisse.
        SEMI "XXXXXXX.","X.....X.","XXXXXXX."
        SEMI "X.....X.","XXXXXXX.","........"
; Un baril.
        SEMI "..XXXX..",".X....X.",".XXXXXX."
        SEMI ".X....X.","..XXXX..","........"
; Un marron.
        SEMI "......XX",".....X..",".XXXXXX."
        SEMI ".X.XX.X.",".XXXXXX.","........"
; La caisse brule.
        SEMI "X..X..X.",".X...X..","XXX.XXX."
        SEMI "X..X..X.","XX.XX.X.","..X..X.."
        SEMI "..X..X..","X..X..X.","X.XX.XX."
        SEMI ".X...X..","X.XXX.X.","X..X...."
; Une fusee va tomber.
        SEMI "XX....XX","X......X","...XX..."
        SEMI "...XX...","X......X","XX....XX"
        SEMI "........","..X..X..","...XX..."
        SEMI "...XX...","..X..X..","........"
; Les quatre artificiers, tournes a gauche, deux pas chacun.
LOOKS:  DB 6
        GFX "..XXXX.."
        GFX "XXXXXXX."
        GFX "..X.XXX."
        GFX "..XXXX.."
        GFX ".XXXXXX."
        GFX "..X..XX."
        DB 6
        GFX "..XXXX.."
        GFX "XXXXXXX."
        GFX "..X.XXX."
        GFX "..XXXX.."
        GFX ".XXXXXX."
        GFX ".XX..X.."
        DB 6
        GFX "....X..."
        GFX "...XXX.."
        GFX "..XXXXX."
        GFX "..X.X.X."
        GFX ".X.XX.X."
        GFX "..X..XX."
        DB 6
        GFX "....X..."
        GFX "...XXX.."
        GFX "..XXXXX."
        GFX "..X.X.X."
        GFX ".X.XX.X."
        GFX ".XX..X.."
        DB 6
        GFX ".XX..XX."
        GFX ".XXXXXX."
        GFX "..X.XX.."
        GFX "...XX..."
        GFX "..X..X.."
        GFX "..X..XX."
        DB 6
        GFX ".XX..XX."
        GFX ".XXXXXX."
        GFX "..X.XX.."
        GFX "...XX..."
        GFX "..X..X.."
        GFX ".XX..X.."
        DB 6
        GFX "XX......"
        GFX ".XXXXX.."
        GFX "XX.XXXXX"
        GFX "..XXXX.."
        GFX "..X..X.."
        GFX "..X..XX."
        DB 6
        GFX "XX......"
        GFX ".XXXXX.."
        GFX "XX.XXXXX"
        GFX "..XXXX.."
        GFX "..X..X.."
        GFX ".XX..X.."
; Touche : roussi, puis en fumee.
IBURN:  DB 6
        GFX "X..X..X."
        GFX ".XXXXX.."
        GFX "..X.X.X."
        GFX ".X.XX..."
        GFX "X..XX.X."
        GFX "..X..X.."
IBURN2: DB 6
        GFX ".X..X..X"
        GFX "..XXXXX."
        GFX ".X.X.X.."
        GFX "...XX.X."
        GFX ".X.XX..X"
        GFX "..X..X.."
ISMOKE: DB 6
        GFX "........"
        GFX "...XX..."
        GFX "..X..X.."
        GFX "..X..X.."
        GFX "...XX..."
        GFX "....X..."
ISMOKE2:DB 6
        GFX "..X..X.."
        GFX ".X....X."
        GFX "........"
        GFX "....X..."
        GFX "...X...."
        GFX "........"
; Le bouquet de la fin : trois tailles.
IBOOM:  DB 7
        GFX "........"
        GFX "........"
        GFX "...X...."
        GFX "..X.X..."
        GFX "...X...."
        GFX "........"
        GFX "........"
        DB 7
        GFX "........"
        GFX "...X...."
        GFX ".X.X.X.."
        GFX "..X.X..."
        GFX ".X.X.X.."
        GFX "...X...."
        GFX "........"
        DB 7
        GFX "X..X..X."
        GFX "...X...."
        GFX ".X...X.."
        GFX "X.....X."
        GFX ".X...X.."
        GFX "...X...."
        GFX "X..X..X."

LOGO:
        SEMI "................................................................................................................................",".........XX....XX..XXXXXXX...XXXXXX..XX...XX..XXXXXXX...........XXXXXX...XXXXXX...XX....XX..XXXXXXX...XXXXXXXX..XXXXXXX.........",".........XXX..XXX..XXXXXXX..XXXXXXX..XX...XX..XXXXXXX..........XXXXXXX..XXXXXXXX..XX....XX..XXXXXXXX..XXXXXXXX..XXXXXXX........."
        SEMI ".........XXXXXXXX..XX.......XX.......XX...XX..XX...............XX.......XX....XX..XX....XX..XX....XX.....XX.....XX..............",".........XX.XX.XX..XXXXX....XX.......XXXXXXX..XXXXX............XX.......XX....XX..XX....XX..XXXXXXXX.....XX.....XXXXX...........",".........XX....XX..XX.......XX.......XXXXXXX..XX...............XX.......XX....XX..XX....XX..XXXXXXX......XX.....XX.............."
        SEMI ".........XX....XX..XX.......XX.......XX...XX..XX...............XX.......XX....XX..XX....XX..XX..XX.......XX.....XX..............",".........XX....XX..XXXXXXX..XXXXXXX..XX...XX..XXXXXXX..........XXXXXXX..XXXXXXXX..XXXXXXXX..XX...XX......XX.....XXXXXXX.........",".........XX....XX..XXXXXXX...XXXXXX..XX...XX..XXXXXXX...........XXXXXX...XXXXXX....XXXXXX...XX....XX.....XX.....XXXXXXX........."

; Les places. Un quart du plan, quatre rangees de huit, les autres en miroir :
; # maison, ? caisse probable, : poudre, K baril. Puis les rivaux : combien,
; leurs marrons, leur portee, leur vitesse, leur talent sur 255. Le nom, le
; conseil.
STAGETAB:
        DW STAGE1,STAGE2,STAGE3,STAGE4,STAGE5,STAGE6,STAGE7,STAGE8
STAGE1: DB "..???.??"
        DB ".#.#?#.:"
        DB "??.??..:"
        DB "?#??#.#:"
        DB 1,1,2,22,150
        DB "LA COUR",0
        DB "UN MARRON POSE NE LAISSE PLUS PASSER : GARDEZ UNE SORTIE.",0
STAGE2: DB "..??.??."
        DB ".##?##?."
        DB "??.?.???"
        DB ":::#?#.K"
        DB 2,1,2,24,160
        DB "LE MARCHE",0
        DB "UN BARIL SAUTE DES QU'UNE FLAMME LE TOUCHE.",0
STAGE3: DB "..?.??.?"
        DB ".#?##?#?"
        DB "?.:::::."
        DB "?#?#?#?#"
        DB 2,1,2,26,180
        DB "LE QUAI",0
        DB "LA POUDRE PORTE LE FEU DE CASE EN CASE.",0
STAGE4: DB "..??#??."
        DB ".?.??.?#"
        DB "#?#?#?.?"
        DB "::::::::"
        DB 3,1,2,26,180
        DB "LA GARE",0
        DB "LE SAC PERCE SEME DE LA POUDRE DERRIERE VOUS.",0
STAGE5: DB "..?#?.??"
        DB ".??#?#?#"
        DB "??.?...."
        DB "#?#K..:."
        DB 2,2,3,30,210
        DB "LE THEATRE",0
        DB "AVEC LA MECHE COURTE, FUYEZ PLUS VITE.",0
STAGE6: DB "..?.?#?."
        DB ".##?.#?#"
        DB "?#:?.??."
        DB "??:#?#?K"
        DB 3,2,3,30,210
        DB "LES REMPARTS",0
        DB "LE SEAU D'EAU SAUVE UNE FOIS, UNE SEULE.",0
STAGE7: DB "..??#?:?"
        DB ".#?.?#:#"
        DB "??#?.?:."
        DB ":::::::K"
        DB 3,2,3,32,230
        DB "LE MOULIN",0
        DB "UN MARRON EN ALLUME UN AUTRE : PREPAREZ VOS CROIX.",0
STAGE8: DB "..?.?.?."
        DB ".#?#?K?#"
        DB "?.:?.??."
        DB "K?:.#?.K"
        DB 3,2,3,34,245
        DB "LA GRAND-PLACE",0
        DB "LES MEILLEURS ARTIFICIERS DU PAYS SONT LA.",0

; Textes : adresse, texte.
PANELS: DW VIDEO,TSCORE
        DW VIDEO+13,TBEST
        DW VIDEO+28,TLIVES
        DW VIDEO+40,TTIME
        DW VIDEO+56,TPLACE
        DW 0
PANELD: DW VIDEO,TP1
        DW VIDEO+14,TP2
        DW VIDEO+40,TTIME
        DW 0
KITW:   DW BUF+15*64,TKIT
        DW BUF+15*64+11,TREACH
        DW 0
CARDD:  DW VIDEO+5*64+16,TP1
        DW VIDEO+5*64+30,TP2
        DW 0
TITLEW: DW VIDEO+4,TSCORE
        DW VIDEO+50,TBEST
        DW BUF+5*64+2,TPITCH
        DW BUF+8*64+7-64,TI1
        DW BUF+7*64+39,TI2
        DW BUF+9*64+7,TI3
        DW BUF+9*64+39,TI4
        DW BUF+11*64+7,TI5
        DW BUF+11*64+39,TI6
        DW BUF+15*64+2,TSTART_
        DW 0
ENDW:   DW BUF+13*64+8,TEND1
        DW BUF+14*64+9,TEND2
        DW 0
TSCORE: DB "SCORE",0
TBEST:  DB "RECORD",0
TLIVES: DB "VIES",0
TTIME:  DB "TEMPS",0
TPLACE: DB "PLACE",0
TP1:    DB "JOUEUR 1",0
TP2:    DB "JOUEUR 2",0
TKIT:   DB "MARRONS",0
TREACH: DB "PORTEE",0
TSHORT: DB "MECHE COURTE",0
TPAIL:  DB "SEAU",0
TRIVAL: DB "RIVAUX",0
TPITCH: DB "LE DERNIER ARTIFICIER DEBOUT GAGNE.",0
TI1:    DB "UN MARRON DE PLUS",0
TI2:    DB "PORTEE PLUS LONGUE",0
TI3:    DB "CHAUSSURES RAPIDES",0
TI4:    DB "MECHE COURTE",0
TI5:    DB "SEAU D'EAU",0
TI6:    DB "SAC DE POUDRE",0
TONE:   DB "FLECHES : MARCHER.   ESPACE OU ENTER : POSER UN MARRON.",0
TTWO:   DB "J1 : FLECHES ET ENTER.   J2 : E S D F ET ESPACE.       ",0
TSTART_:DB "ESPACE POUR COMMENCER   P PAUSE   M MUSIQUE   BREAK FIN",0
TPAUSE: DB " PAUSE : P ",0
TOVER:  DB " FIN DE LA FETE ",0
TWIN1:  DB " LE JOUEUR 1 RESTE SEUL DEBOUT ",0
TWIN2:  DB " LE JOUEUR 2 RESTE SEUL DEBOUT ",0
TWIN3:  DB " UN RIVAL RESTE SEUL DEBOUT ",0
TDRAW:  DB " PERSONNE N'EST RESTE DEBOUT ",0
TCHAMP: DB " ... ET GAGNE LE CONCOURS ! ",0
TSKY:   DB "BOUQUET FINAL",0
TEND1:  DB "LES HUIT PLACES SONT A VOUS. LE BOUQUET AUSSI !",0
TEND2:  DB "LA FETE RECOMMENCE, AVEC DES RIVAUX PLUS VIFS.",0
TGAMES: DB "< 1 JOUEUR, CONTRE LA MACHINE >         ",0
        DB "< 1 JOUEUR, DEPUIS LA PLACE 5 >         ",0
        DB "< 2 JOUEURS, FACE A FACE >              ",0
        DB "< 2 JOUEURS ET 2 RIVAUX >               ",0

; La musique du jeu : air original, 0 pour un silence.
SONG:   DB 54,0,68,80,0,68,54,0,60,0,72,90,0,72,60,0
        DB 68,0,80,107,0,101,90,80,72,0,60,0,40,0,0,0
        DB 54,0,68,80,0,68,90,0,80,72,68,60,68,0,0,0
        DB 72,0,90,72,68,0,80,68,60,68,72,51,54,0,40,0
; Pendant le bouquet final.
SKYSONG: DB 45,54,68,90,0,68,54,0,42,51,60,85,0,60,51,0

; Bruitages : images, pas, bruit ; 0 a la fin.
; Un marron est pose.
XLAY:
        DB 1
        DW 500*1024/FS
        DB 0
        DB 1
        DW 300*1024/FS
        DB 0
        DB 0
; L'eclat.
XBOOM:
        DB 2
        DW 900*1024/FS
        DB 7
        DB 3
        DW 500*1024/FS
        DB 5
        DB 4
        DW 250*1024/FS
        DB 3
        DB 3
        DW 120*1024/FS
        DB 1
        DB 0
; Du materiel.
XITEM:
        DB 2
        DW 700*1024/FS
        DB 0
        DB 2
        DW 900*1024/FS
        DB 0
        DB 3
        DW 1200*1024/FS
        DB 0
        DB 0
; Le seau d'eau.
XPAIL:
        DB 2
        DW 1500*1024/FS
        DB 7
        DB 2
        DW 1100*1024/FS
        DB 7
        DB 2
        DW 800*1024/FS
        DB 3
        DB 3
        DW 1000*1024/FS
        DB 0
        DB 0
; Un artificier est touche.
XDEATH:
        DB 3
        DW 700*1024/FS
        DB 3
        DB 3
        DW 550*1024/FS
        DB 3
        DB 3
        DW 430*1024/FS
        DB 1
        DB 4
        DW 320*1024/FS
        DB 0
        DB 5
        DW 200*1024/FS
        DB 0
        DB 0
; Le bouquet final commence.
XALARM:
        DB 4
        DW 900*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 4
        DW 900*1024/FS
        DB 0
        DB 2
        DW 0
        DB 0
        DB 8
        DW 1200*1024/FS
        DB 0
        DB 0
; Une fusee tombe.
XFALL:
        DB 2
        DW 1500*1024/FS
        DB 0
        DB 2
        DW 1350*1024/FS
        DB 0
        DB 2
        DW 1200*1024/FS
        DB 0
        DB 2
        DW 1050*1024/FS
        DB 0
        DB 2
        DW 900*1024/FS
        DB 0
        DB 0
; Une vie de plus.
XLIFE:
        DB 3
        DW 800*1024/FS
        DB 0
        DB 3
        DW 1000*1024/FS
        DB 0
        DB 3
        DW 1200*1024/FS
        DB 0
        DB 6
        DW 1600*1024/FS
        DB 0
        DB 0

; Airs a deux voix. Duree en vingtiemes de seconde.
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
; A vos places.
JGO:
        DB 3
        DW NG4,NC3
        DB 3
        DW NG4,NE3
        DB 3
        DW NG4,NG3
        DB 6
        DW NC5,NC4
        DB 2
        DW 0,0
        DB 0
; Avant une manche.
JCARD:
        DB 4
        DW NE4,NC3
        DB 2
        DW NF4,NG3
        DB 2
        DW NG4,NC4
        DB 6
        DW NA4,NF3
        DB 2
        DW NG4,NA3
        DB 4
        DW NE4,NG3
        DB 4
        DW NF4,ND3
        DB 4
        DW ND4,NG3
        DB 8
        DW NC4,NC3
        DB 0
; Il a gagne la manche.
JCLEAR:
        DB 2
        DW NG4,NE3
        DB 2
        DW NC5,NE3
        DB 2
        DW NE5,NG3
        DB 4
        DW ND5,NG3
        DB 2
        DW NB4,NG3
        DB 2
        DW NC5,NA3
        DB 2
        DW ND5,NB3
        DB 4
        DW NE5,NC4
        DB 3
        DW NG5,NG3
        DB 8
        DW NC5,NC3
        DB 0
; Fin de partie.
JOVER:
        DB 6
        DW NA4,NF3
        DB 3
        DW NG4,NF3
        DB 3
        DW NF4,ND3
        DB 6
        DW NE4,NA3
        DB 3
        DW ND4,NF3
        DB 3
        DW NE4,NE3
        DB 6
        DW NC4,NE3
        DB 12
        DW NA3,NA2
        DB 0
; Le concours est gagne.
JEND:
        DB 4
        DW NC5,NF3
        DB 4
        DW NA4,NC4
        DB 4
        DW NC5,NA3
        DB 8
        DW NF5,NF3
        DB 4
        DW NE5,NG3
        DB 4
        DW NC5,NE3
        DB 8
        DW ND5,NB3
        DB 4
        DW NG4,NG3
        DB 4
        DW NB4,ND3
        DB 6
        DW NC5,NC3
        DB 2
        DW ND5,NE3
        DB 4
        DW NE5,NG3
        DB 4
        DW ND5,NF3
        DB 4
        DW NB4,NG3
        DB 12
        DW NC5,NC3
        DB 0
; Page de titre : une marche de fete. Air original.
TUNE:
        DB 4
        DW NG4,NC3
        DB 2
        DW NE4,NG3
        DB 2
        DW NG4,NC4
        DB 4
        DW NC5,NE3
        DB 4
        DW NG4,NG3
        DB 4
        DW NA4,NF3
        DB 2
        DW NF4,NC4
        DB 2
        DW NA4,NA3
        DB 4
        DW NG4,NE3
        DB 4
        DW 0,NC3
        DB 4
        DW NF4,ND3
        DB 2
        DW ND4,NA3
        DB 2
        DW NF4,ND3
        DB 4
        DW NB4,NG3
        DB 4
        DW NA4,NB3
        DB 4
        DW NG4,NC3
        DB 2
        DW NF4,NE3
        DB 2
        DW NE4,NG3
        DB 4
        DW ND4,NG2
        DB 4
        DW 0,NG3
        DB 4
        DW NG4,NC3
        DB 2
        DW NE4,NG3
        DB 2
        DW NG4,NC4
        DB 4
        DW NC5,NE3
        DB 4
        DW NE5,NG3
        DB 4
        DW ND5,NF3
        DB 2
        DW NC5,NA3
        DB 2
        DW NA4,NC4
        DB 4
        DW NB4,NE3
        DB 4
        DW 0,NB3
        DB 4
        DW NA4,NF3
        DB 2
        DW NC5,NA3
        DB 2
        DW NA4,NF3
        DB 4
        DW NG4,NE3
        DB 4
        DW NE4,NC4
        DB 4
        DW NF4,ND3
        DB 2
        DW NB3,NG3
        DB 2
        DW ND4,NG2
        DB 6
        DW NC4,NC3
        DB 6
        DW 0,NC3
        DB 0
CODEEND:

; ======================================================================
; MEMOIRE DE TRAVAIL
; ======================================================================
        ORG VARS
ZEROS:                  ; remis a zero a chaque manche
FIGHT:  DS 4*FSIZE      
FIGHTE:
SLOT:   DS SLOTN*SSIZE  
HANDS:  DS 6            ; touches des deux joueurs, voir HAND
FRAME:  DS 1            
ENDT:   DS 1            ; images avant la fin de la manche, 0 : elle continue
POWN:   DS 1            ; il y a de la poudre sur la place
HOTN:   DS 1            ; quelque chose brule
ALIVE:  DS 1            
MUSN:   DS 1            
MUSI:   DS 1            
FLAME:  DS 1            ; proprietaire et duree des flammes
; Reflexion.
TSTATE: DS 1            
TMODE:  DS 1            ; 1 : il essaie de poser
TS:     DS 1            ; d'ou il part
TGT:    DS 1            ; l'adversaire vise
TGTB:   DS 1            
ESC:    DS 1            ; il est en danger
READY:  DS 1            
DANY:   DS 1            ; un danger quelque part
TROW:   DS 1            
RNG:    DS 1            
WHEN:   DS 1            
CODE:   DS 1            
APARTC: DS 1            
QHEAD:  DS 1            
QTAIL:  DS 1            ; juste apres QHEAD
BESTV:  DS 1            ; la meilleure case : valeur, code
BESTC:  DS 1            
BESTW:  DS 1            ; et s'il faut y poser
ZEROE:
TIX:    DS 2            ; celui qui reflechit
KIT:    DS 6            ; materiel garde d'une place a l'autre
FOE:    DS 4            ; celui des rivaux
WINS:   DS 3            ; manches gagnees : joueur 1, joueur 2, rivaux
WINX:   DS 1            
GAME:   DS 1            ; jeu choisi au titre, 0 a 3
DUEL:   DS 1            ; 0 : un joueur ; 2, 3 : deux
STAGE:  DS 1            
ROUND:  DS 1            
LIVES:  DS 1            
EXTRA:  DS 1            
SCORE:  DS 3            
BEST:   DS 3            
LAST:   DS 3            
DEMO:   DS 1            
DEMOT:  DS 2            
WHICH:  DS 1            ; place de la demonstration
WAITING:DS 2            
LISTEN: DS 1            
SEED:   DS 2            
TPTR:   DS 2            
SPTR:   DS 2            
SCNT:   DS 1            
PRIO:   DS 1            
NOISE:  DS 1            
HUMON:  DS 1            
OLDM:   DS 1            
WHO:    DS 1            
TIME:   DS 1            
TIMEC:  DS 1            
RATE:   DS 1            ; images entre deux fusees
SPARE:  DS 1            ; passages en reserve, pour les essais
UPTR:   DS 2            
DFACE:  DS 1            
DROWS:  DS 1            
DODD:   DS 1            
DHI:    DS 1            
BX:     DS 1            
BY:     DS 1            
VAREND:
        END START
